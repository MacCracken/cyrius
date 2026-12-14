#!/bin/sh
# cx_guest_environment.sh — 6.7.20 (issues/archived/2026-12-12-cx-guest-has-no-environment-on-macos-and-windows-hosts.md;
# the user's D16, 2026-12-13: "a cx guest sees the host's environment on every host: cxvm serves its own
# environment and never opens a /proc path off Linux"), and 6.7.20's a6 (2026-12-13: a guest's path_which keeps
# Linux's PATH rules on every host, so on a Windows host, whose PATH holds no `/`-absolute entry, it answers 0 — E11).
#
# THE DEFECT. A cx guest is compiled for x86_64 Linux, so lib/io.cyr's _env_load opened /proc/self/environ
# through cxvm's host open. On a Linux host that read cxvm's own environment; a Mac has no /proc and a
# Windows host none either, so on ecb's, ach's and cass's cxvm every variable read as unset: the filed
# repro (env_block, getenv("PATH"), path_which("sh")) exited 7 there and 0 on Linux. And a Windows host's
# open reached `\proc\self\environ` on the current drive, a path any local user can create — measured on
# cass at the base (22830e640): with C:\proc\self\environ planted as `PATH=C:\planted`, the guest's
# getenv("PATH") answered C:\planted and its env_block was the planted 16 bytes. Under wine the same
# open reaches the LINUX /proc through Z: (wine maps a `/`-rooted path that exists on the Unix side to
# it, through Z:, and roots any other on the current drive), so a PE cxvm there served the guest wine's
# Unix environment, not the Windows one.
#
# THE FIX. cxvm serves its own process environment through two cx host calls lib/io.cyr defines
# (_CX_SYS_ENVIRON = 0x10000: the block; _CX_SYS_GETENV = 0x10001: one name, as the host looks it up —
# case-insensitively on Windows), and off Linux a guest path naming /proc answers -ENOENT without
# reaching the host (programs/cxvm.cyr `_cx_hostpath`): read as Linux reads it, and on a Windows host
# also as Windows resolves it (`_cx_win_names_proc`: GetFullPathNameW's form, a `\\?\` / `\\.\` / `\??\`
# prefix taken off, `proc` in any case first under a drive's or a share's root). A Windows host's
# block is GetEnvironmentStringsW's less the entries with an empty name (`=C:=C:\dir`, each drive's
# working directory). 6.7.20's a11 widened the Windows rule to every Linux system root, /proc among
# them (`_cx_names_root`, `_cx_win_names_root` — its rows are cx_guest_system_roots.sh's).
#
# ROWS
#   E1  the filed repro, verbatim, on the x86_64 cxvm: exit 0
#   E2  under `env -i` with five variables (an empty value, a value holding `=`, UTF-8, a 70,000-byte
#       value, and one after it): the guest's env_block on the x86_64 cxvm is exactly the block those
#       variables make, byte for byte, and equals the native program's (the oracle)
#   E3  the guest's getenv on the x86_64 cxvm under that environment prints what the native program
#       prints, and the expected lines: set / `cy_a` unset (Linux is case-sensitive) / set and empty
#       `[]` / unset / UTF-8 / a value holding `=` / a name that is a prefix of a set one unset / the
#       70,000-byte value whole / the variable past it
#   E4  an OLD guest's own open of /proc/self/environ on the x86_64 cxvm reads the host's environment
#       (a Linux host's /proc is its kernel's: the rule is off there)
#   E5  E1-E3 on an aarch64 cxvm under qemu-aarch64 (named SKIP without qemu; pi runs it for real)
#   E6  on a PE cxvm under wine: the repro exits 4 — env_block and getenv("PATH") answer (bits 1 and 2
#       clear) and path_which("sh") is 0 (6.7.20's a6: a guest keeps Linux's PATH rules on every host, and
#       a Windows PATH holds no `/`-absolute entry; the PE cxvm serves no stat either); getenv looks a
#       name up as Windows does (`cy_a` finds CY_A), empty / unset / UTF-8 / `=` values as on Linux
#   E7  on that PE cxvm, started by cmd.exe (which puts `=Z:=Z:\…`, its working directory, in the block
#       it hands a child — the premise, read by a native PE probe): the guest's block holds no entry whose
#       name is empty
#   E8  on that PE cxvm: every guest path naming /proc as Linux reads it answers -2 without reaching the
#       host — open of /proc/self/environ, //proc/…, /./proc/…, /../proc/…, /proc itself, and access /
#       stat / readlink / mkdir / unlink under /proc — while a relative `proc/…` and `C:/cy_ctl/proc/…`
#       (absolute, with a `proc` component further down) reach the host (the controls)
#   E9  on that PE cxvm: every spelling Windows resolves to `<drive>:\proc` answers -2 too (Z: is the
#       drive under wine, the Unix root, so each one that got through OPENED the Linux /proc) — /PROC,
#       /Proc, /proc\self, \proc\self, /usr/../proc, /zz_nonexist/../proc, /proc./self, Z:/proc,
#       Z:\proc, //?/Z:/proc, \\?\Z:\proc, \\.\Z:\proc, \??\Z:\proc (the NT namespace CreateFileW takes
#       verbatim), //?/unix/proc (wine's Unix namespace), \\?\Z:\..\proc, access of `/proc. ` (the
#       trailing dot and space go) and stat of /PROC/self — while a drive-relative `Z:proc/…`, a
#       relative `PROC/…` and `C:/cy_ctl/PROC/…` reach the host. The absolute controls (E8's and E9's)
#       live in C:\cy_ctl on the private prefix's C:, never under $T: $T's first component can be a
#       system root itself (/tmp with TMPDIR unset, or a TMPDIR under /run or /usr), which a Windows
#       host's cxvm refuses by 6.7.20's a11 — the 6.7.20 w3cx review's find
#   E10 the plant itself, under wine with the working directory on its C: (the prefix's drive_c) and
#       C:\proc\self\environ planted as `PATH=C:\planted` (wine roots a `/` path on the current drive
#       when the Unix side lacks it): /PROC/…, \proc\…, C:/proc/…, /x/../Proc./… and \\?\C:\proc\…
#       answer -2, and neither getenv("PATH") nor env_block holds the planted value
#   E11 a6 on that PE cxvm (6.7.20's a6: a guest's path_which keeps Linux's PATH rules on a Windows host
#       and answers 0 there), the working directory on wine's C:, a runnable `sh` and `sh.exe` planted
#       wherever a Windows entry or a fragment of one lands — C:\cy_pwa, C:\cy_pwb (the entries),
#       C:\cy_pwa;C (`/cy_pwa;C`, the `/`-rooted fragment `:` cuts from `C:/cy_pwa;C:/cy_pwb`, on the
#       current drive) and C:\cy_e11\C (the relative fragment `C`, in the working directory):
#       (a) what the PE cxvm serves a path_which there — access reaches each plant by the fragment's
#       guest path (the premise: a stat that reached the host would find one), while stat, fork,
#       execve and execveat answer -38 (no route; the exec calls have none on any host); (b) with `PATH=C:\cy_pwa;C:\cy_pwb`
#       (the brief's shape: every fragment relative, skipped by rule 1), `PATH=C:/cy_pwa;C:/cy_pwb`
#       (two `/`-rooted fragments the guest stats and cxvm answers -38) and the same list as `Path=`
#       (cass's spelling, which the Linux rule does not read as PATH), path_which("sh") is 0 and no host
#       file call names a plant — WINEDEBUG=trace+file shows no NT name resolved to one, where (a)'s
#       traced run shows each (the control that the trace sees such a call). GetFullPathNameW (the a11
#       root check) is string work on Windows; wine's probes the Unix side (`\??\unix\cy_pwb`, never
#       found), which names no plant.
#   (named SKIP for E6-E11 without wine; cass runs the filed repro and a planted C:\proc for real)
#
# MUTATION LEDGER (6.7.20, measured; each a scratch copy of the tree with the gate run from it):
#   MU1 the base cxvm (programs/cxvm.cyr at 22830e640) -> RED 12 of 13: E1-E3 on x86 and E5 on aarch64
#       (the repro exits 7, the block 0 B, every value unset: the guest's host calls answer -38), E6
#       (exit 7, every value unset), E7 (`block none`), E8 (mask 0x08fd: the /proc opens, access, stat
#       and readlink reach wine's Unix /proc through Z:, and CY_DIR reads unset), E9 (mask 0x41bfff:
#       MU6's, and CY_DIR unset), E10 (mask 0x7f: MU6's, and no environment served); E4 stays green
#   MU2 `_cx_hostpath` without either /proc rule -> RED 3: E8 (mask 0x00fd — `//proc/…` is a UNC name
#       to wine, and mkdir / unlink under /proc answer the host's -2 either way), E9 and E10 (MU6's)
#   MU3 `_cx_win_env_read` keeping the entries with an empty name -> RED 1: E7
#       (`block HAS AN ENTRY WITH AN EMPTY NAME`)
#   MU4 `_cx_host_getenv` reading the block on Windows too (no GetEnvironmentVariableW) -> RED 1: E6
#       (`cy_a <unset>`)
#   MU5 lib/io.cyr's _env_load without its cx arm (the guest opens /proc/self/environ, as through
#       6.7.19) -> RED 3: E6 (the repro exits 5: env_block 0 — the PE cxvm refuses the /proc path —
#       while getenv still answers; `block none`) and E7 (`block none`); the Linux legs stay green,
#       because a Linux host's /proc is its kernel's
#   MU6 `_cx_hostpath` without `_cx_win_names_proc` (now `_cx_win_names_root`; the Linux reading alone,
#       as first committed — the 6.7.20 review's find) -> RED 2: E9 (mask 0x01bfff: every open but \\?\Z:\..\proc, which
#       wine answers -2 itself, OPENED the Linux /proc/self/environ through Z:, access of `/proc. `
#       reached /proc, and stat of /PROC/self answered -38, the PE cxvm's missing stat, not the
#       refusal) and E10 (mask 0x1f: all five spellings read the planted C:\proc\self\environ, the
#       served environment stayed the real one); E8 stays green
#   (a6, 6.7.20 — E11; what a6 rules out, put in by hand:)
#   MU7 `_cx_host_stat` given a Windows route (a regular 0755 file wherever the host's access finds one)
#       -> RED 2: E11 (a) (`pwserve bad=0x08`: stat answered 0) and E11 (b) shape 2 (path_which("sh")
#       answered `/cy_pwa;C/sh` — the fragment `:` cuts from `C:/cy_pwa`, the plant on the current drive —
#       and the trace resolved `\??\C:\cy_pwa;C\sh`)
#   MU8 MU7 and lib/process.cyr's `_pwh_absolute` taking a relative entry -> RED 2: E11 (a), and E11 (b)
#       shapes 1 and 2 answer `C/sh` (the relative fragment `C`, the working directory's plant)
#   MU9 MU7 and `_pwh_is_path_var` matching `PATH` in any case -> RED 2: E11 (a), and E11 (b) shapes 2
#       and 3 (`Path=`) answer `/cy_pwa;C/sh`; the case fold alone (no stat route) stays green
#   MU10 E11 (a)'s run untraced (WINEDEBUG=-all) -> RED 1: E11 (a) (`the trace names 0 of the 3 plants`)
#   (the 6.7.20 w3cx review: E8's and E9's absolute controls were `$T/w/…`, so with TMPDIR unset — $T
#   under /tmp, a root a11 refuses — they read RED, `procpath bad=0x0800` / `procwin bad=0x400000`; they
#   are C:/cy_ctl/… now, green with TMPDIR under /dev/shm and /run/user/<uid> (root-named) as under a
#   cache directory. Measured on them:)
#   MU11 `_cx_win_names_root` reading every component of a drive path (`_cx_wany_root(w)` for
#       `_cx_wroot_at(w, 3)`) -> RED 2: E8 (0x0800) and E9 (0x400000) — the controls see a rule too wide
#   MU1 re-measured -> RED 15 of 15: the base cxvm refuses the tree's .cyx format version 2 (6.7.20's a7)
#
# COMPILERS. CC=${CYCC:-build/cycc}; the cx compiler, cxvm (x86, aarch64, PE) and the aarch64 / PE cross
# compilers are built from THIS tree (CYCC_CX / CXVM override the first two). Exit 77 = could not run.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
_abs() { case $1 in /*|'') printf '%s' "$1" ;; *) printf '%s/%s' "$(pwd)" "$1" ;; esac; }
CC=$(_abs "${CYCC:-$ROOT/build/cycc}")
CYCC_CX=$(_abs "${CYCC_CX:-}")
CXVM=$(_abs "${CXVM:-}")
G=cx_guest_environment
[ -x "$CC" ] || { echo "SKIP: $G — no compiler at $CC (exit 77: a SKIP, not a PASS)"; exit 77; }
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
if [ -n "$CXVM" ]; then VM=$CXVM; else
    VM=$T/cxvm
    _build "$VM" programs/cxvm.cyr || { echo "FAIL: $G — cannot build cxvm from programs/cxvm.cyr"; sed -n 1,3p "$VM.err"; exit 1; }
fi

# ── the fixtures (guests; dump / look also build natively as the oracle) ──
cat > "$T/repro.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/process.cyr"
alloc_init();
var len = 0; var b = env_block(&len); var p = getenv("PATH"); var w = path_which("sh");
var r = 0; if (b == 0) { r = r + 1; } if (p == 0) { r = r + 2; } if (w == 0) { r = r + 4; }
syscall(SYS_EXIT, r);
EOF
cat > "$T/dump.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var len = 0;
var b = env_block(&len);
var o = 0;
while (b != 0 && o < len) {
    var w = syscall(SYS_WRITE, 1, b + o, len - o);
    if (w <= 0) { syscall(SYS_EXIT, 3); }
    o = o + w;
}
syscall(SYS_EXIT, 0);
EOF
cat > "$T/look.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
fn _say(s): i64 { syscall(SYS_WRITE, 1, s, strlen(s)); return 0; }
fn _dec(v): i64 {
    var nb[24];
    var k = 23;
    if (v == 0) { store8(&nb + k, 48); k = k - 1; }
    while (v > 0) { store8(&nb + k, 48 + v % 10); v = v / 10; k = k - 1; }
    syscall(SYS_WRITE, 1, &nb + k + 1, 23 - k);
    return 0;
}
# NAME [value], NAME <unset>; a value past 40 bytes as its length and its last 3 bytes.
fn _show(n): i64 {
    var v = getenv(n);
    _say(n);
    if (v == 0) { _say(" <unset>\n"); return 0; }
    var l = strlen(v);
    _say(" [");
    if (l > 40) { _say("len="); _dec(l); _say(" ..."); _say(v + l - 3); } else { _say(v); }
    _say("]\n");
    return 0;
}
_show("CY_A"); _show("cy_a"); _show("CY_EMPTY"); _show("CY_UNSET"); _show("CY_U8"); _show("CY_EQ");
_show("CY_PRE"); _show("CY_BIG"); _show("CY_LAST");
var len = 0;
var b = env_block(&len);
var i = 0;
var e = 0;
while (i < len) {
    if (load8(b + i) == 61) { e = e + 1; }
    while (i < len && load8(b + i) != 0) { i = i + 1; }
    i = i + 1;
}
if (b == 0) { _say("block none\n"); } elif (e == 0) { _say("block every entry named\n"); } else { _say("block HAS AN ENTRY WITH AN EMPTY NAME\n"); }
syscall(SYS_EXIT, 0);
EOF
# An OLD guest's environment read: its own open of /proc/self/environ (the 6.7.19 lib/io.cyr shape).
cat > "$T/oldproc.cyr" <<'EOF'
var buf[4096];
var fd = syscall(2, "/proc/self/environ", 0, 0);
if (fd < 0) { syscall(60, 100 - fd); }
var n = syscall(0, fd, &buf, 4096);
if (n > 0) { syscall(1, 1, &buf, n); }
syscall(60, 0);
EOF
# Every resolved path naming /proc answers -2 off Linux; the controls reach the host. One bit per row.
cat > "$T/procpath.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var bad = 0;
var st[160];
var lb[64];
if (syscall(2, "/proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 1; }
if (syscall(2, "//proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 2; }
if (syscall(2, "/./proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 4; }
if (syscall(2, "/../proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 8; }
if (syscall(2, "/proc", 0, 0) != 0 - 2) { bad = bad | 16; }
if (syscall(21, "/proc/self/environ", 0) != 0 - 2) { bad = bad | 32; }
if (syscall(4, "/proc/self", &st) != 0 - 2) { bad = bad | 64; }
if (syscall(89, "/proc/self/exe", &lb, 64) != 0 - 2) { bad = bad | 128; }
if (syscall(83, "/proc/cy_made", 448) != 0 - 2) { bad = bad | 256; }
if (syscall(87, "/proc/cy_gone") != 0 - 2) { bad = bad | 512; }
var rel = syscall(2, "proc/self/environ", 0, 0);
if (rel < 0) { bad = bad | 1024; } else { syscall(3, rel); }
var d = getenv("CY_DIR");
if (d == 0) { bad = bad | 2048; }
else {
    var dl = strlen(d);
    var ab = alloc(dl + 32);
    memcpy(ab, d, dl);
    memcpy(ab + dl, "/proc/self/environ", 19);
    var af = syscall(2, ab, 0, 0);
    if (af < 0) { bad = bad | 2048; } else { syscall(3, af); }
}
var hx = "0123456789abcdef";
syscall(1, 1, "procpath bad=0x", 15);
var sh = 12;
while (sh >= 0) { syscall(1, 1, hx + ((bad >> sh) & 15), 1); sh = sh - 4; }
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF

# The spellings Windows resolves to <drive>:\proc (each answers -2 on a Windows host's cxvm), and the
# controls that reach the host from a working directory below the root. One bit per row.
cat > "$T/procwin.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var bad = 0;
var st[160];
if (syscall(2, "/PROC/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x1; }
if (syscall(2, "/Proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x2; }
if (syscall(2, "/proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x4; }
if (syscall(2, "\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x8; }
if (syscall(2, "/usr/../proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x10; }
if (syscall(2, "/zz_nonexist/../proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x20; }
if (syscall(2, "/proc./self/environ", 0, 0) != 0 - 2) { bad = bad | 0x40; }
if (syscall(2, "Z:/proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x80; }
if (syscall(2, "Z:\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x100; }
if (syscall(2, "//?/Z:/proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x200; }
if (syscall(2, "\\\\?\\Z:\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x400; }
if (syscall(2, "\\\\.\\Z:\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x800; }
if (syscall(2, "\\??\\Z:\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x1000; }
if (syscall(2, "//?/unix/proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x2000; }
if (syscall(2, "\\\\?\\Z:\\..\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x4000; }
if (syscall(21, "/proc. ", 0) != 0 - 2) { bad = bad | 0x8000; }
if (syscall(4, "/PROC/self", &st) != 0 - 2) { bad = bad | 0x10000; }
var c1 = syscall(2, "Z:proc/self/environ", 0, 0);
if (c1 < 0) { bad = bad | 0x100000; } else { syscall(3, c1); }
var c2 = syscall(2, "PROC/self/environ", 0, 0);
if (c2 < 0) { bad = bad | 0x200000; } else { syscall(3, c2); }
var d = getenv("CY_DIR");
if (d == 0) { bad = bad | 0x400000; }
else {
    var dl = strlen(d);
    var ab = alloc(dl + 32);
    memcpy(ab, d, dl);
    memcpy(ab + dl, "/PROC/self/environ", 19);
    var af = syscall(2, ab, 0, 0);
    if (af < 0) { bad = bad | 0x400000; } else { syscall(3, af); }
}
var hx = "0123456789abcdef";
syscall(1, 1, "procwin bad=0x", 14);
var sh = 20;
while (sh >= 0) { syscall(1, 1, hx + ((bad >> sh) & 15), 1); sh = sh - 4; }
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF

# A planted C:\proc\self\environ (`PATH=C:\planted`) is never read: the spellings answer -2, and the
# served environment is not the plant. One bit per row.
cat > "$T/plantc.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
alloc_init();
var bad = 0;
if (syscall(2, "/PROC/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x1; }
if (syscall(2, "\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x2; }
if (syscall(2, "C:/proc/self/environ", 0, 0) != 0 - 2) { bad = bad | 0x4; }
if (syscall(2, "/x/../Proc./self/environ", 0, 0) != 0 - 2) { bad = bad | 0x8; }
if (syscall(2, "\\\\?\\C:\\proc\\self\\environ", 0, 0) != 0 - 2) { bad = bad | 0x10; }
var p = getenv("PATH");
if (p == 0) { bad = bad | 0x20; } elif (streq(p, "C:\\planted") == 1) { bad = bad | 0x20; }
var len = 0;
var b = env_block(&len);
var i = 0;
while (b != 0 && i + 10 <= len) {
    if (memeq(b + i, "C:\\planted", 10) == 1) { bad = bad | 0x40; }
    i = i + 1;
}
if (b == 0) { bad = bad | 0x40; }
var hx = "0123456789abcdef";
syscall(1, 1, "plantc bad=0x", 13);
syscall(1, 1, hx + ((bad >> 4) & 15), 1);
syscall(1, 1, hx + (bad & 15), 1);
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF

# E11 (a6): the name the block holds PATH under, getenv("PATH") and path_which("sh"), on one line.
cat > "$T/pwwin.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/process.cyr"
alloc_init();
fn _say(s): i64 { syscall(SYS_WRITE, 1, s, strlen(s)); return 0; }
var len = 0;
var b = env_block(&len);
var nm = "none";
var i = 0;
while (b != 0 && i < len) {
    if (i + 5 <= len && memeq(b + i, "PATH=", 5) == 1) { nm = "PATH"; }
    if (i + 5 <= len && memeq(b + i, "Path=", 5) == 1) { nm = "Path"; }
    while (i < len && load8(b + i) != 0) { i = i + 1; }
    i = i + 1;
}
var p = getenv("PATH");
var w = path_which("sh");
_say("pwwin name="); _say(nm);
_say(" value="); if (p == 0) { _say("<unset>"); } else { _say(p); }
_say(" which="); if (w == 0) { _say("0"); } else { _say(w); }
_say("\n");
syscall(60, 0);
EOF
# E11 (a6): what a Windows host's cxvm serves a path_which. One bit per row.
cat > "$T/pwserve.cyr" <<'EOF'
var bad = 0;
var st[160];
if (syscall(21, "/cy_pwb/sh", 0) != 0) { bad = bad | 0x1; }
if (syscall(21, "/cy_pwa;C/sh", 0) != 0) { bad = bad | 0x2; }
if (syscall(21, "C/sh", 0) != 0) { bad = bad | 0x4; }
if (syscall(4, "/cy_pwb/sh", &st) != 0 - 38) { bad = bad | 0x8; }
if (syscall(57) != 0 - 38) { bad = bad | 0x10; }
if (syscall(59, "C/sh", 0, 0) != 0 - 38) { bad = bad | 0x20; }
if (syscall(322, 0 - 100, "C/sh", 0, 0, 0) != 0 - 38) { bad = bad | 0x40; }
var hx = "0123456789abcdef";
syscall(1, 1, "pwserve bad=0x", 14);
syscall(1, 1, hx + ((bad >> 4) & 15), 1);
syscall(1, 1, hx + (bad & 15), 1);
syscall(1, 1, "\n", 1);
if (bad != 0) { syscall(60, 1); }
syscall(60, 0);
EOF

for f in repro dump look oldproc procpath procwin plantc pwwin pwserve; do
    "$CX" < "$T/$f.cyr" > "$T/$f.cyx" 2> "$T/$f.cxerr" || true
    [ -s "$T/$f.cyx" ] || { echo "FAIL: $G — the $f fixture does not build for cx: $(grep -m1 '^error' "$T/$f.cxerr")"; exit 1; }
done
for f in dump look; do
    _build "$T/$f.nat" "$T/$f.cyr" || { echo "FAIL: $G — the $f fixture does not build natively: $(grep -m1 '^error' "$T/$f.nat.err")"; exit 1; }
done

# The environment of E2 / E3 / E5: the 70,000-byte value and the variable after it put the block past
# 64 KiB; CY_PREFIX makes CY_PRE a prefix of a set name.
BIG=$(head -c 70000 /dev/zero | tr '\0' x)END
_envi() { env -i CY_A=1 CY_EMPTY= CY_U8='café 日' CY_EQ='x=y' CY_PREFIX=1 CY_BIG="$BIG" CY_LAST=last "$@"; }
printf 'CY_A=1\000CY_EMPTY=\000CY_U8=café 日\000CY_EQ=x=y\000CY_PREFIX=1\000CY_BIG=%s\000CY_LAST=last\000' "$BIG" > "$T/want.blk"
cat > "$T/want.look" <<'EOF'
CY_A [1]
cy_a <unset>
CY_EMPTY []
CY_UNSET <unset>
CY_U8 [café 日]
CY_EQ [x=y]
CY_PRE <unset>
CY_BIG [len=70003 ...END]
CY_LAST [last]
block every entry named
EOF

# _linux_leg TAG RUNNER... — E1-E3 through RUNNER (the cxvm, or qemu-aarch64 and an aarch64 cxvm).
_linux_leg() {
    _tag=$1; shift
    mkdir -p "$T/$_tag"
    rc=0; (cd "$T/$_tag" && timeout 120 "$@" < "$T/repro.cyx" > "$T/$_tag/repro.out" 2>&1) || rc=$?
    if [ "$rc" = 0 ]; then ok "$_tag: the filed repro exits 0 (env_block, getenv(\"PATH\"), path_which(\"sh\") all answer)"
    else bad "$_tag: the filed repro exits $rc, want 0 (1 = no env_block, 2 = PATH unset, 4 = path_which 0) $(head -c 200 "$T/$_tag/repro.out")"; fi
    rc=0; (cd "$T/$_tag" && _envi timeout 120 "$@" < "$T/dump.cyx" > "$T/$_tag/dump.out" 2> "$T/$_tag/dump.err") || rc=$?
    if [ "$rc" = 0 ] && cmp -s "$T/$_tag/dump.out" "$T/want.blk" && cmp -s "$T/$_tag/dump.out" "$T/nat.dump"; then
        ok "$_tag: the guest's env_block is exactly the host environment ($(wc -c < "$T/want.blk") B, the native program's too)"
    else bad "$_tag: the guest's env_block (exit $rc, $(wc -c < "$T/$_tag/dump.out") B) is not the host environment ($(wc -c < "$T/want.blk") B) $(head -c 120 "$T/$_tag/dump.err")"; fi
    rc=0; (cd "$T/$_tag" && _envi timeout 120 "$@" < "$T/look.cyx" > "$T/$_tag/look.out" 2>&1) || rc=$?
    if [ "$rc" = 0 ] && cmp -s "$T/$_tag/look.out" "$T/want.look" && cmp -s "$T/$_tag/look.out" "$T/nat.look"; then
        ok "$_tag: getenv answers as the native program does (set, empty, unset, UTF-8, '=', a prefix, 70,003 B, past it)"
    else bad "$_tag: getenv (exit $rc) differs: $(diff "$T/want.look" "$T/$_tag/look.out" | grep '^[<>]' | head -4 | tr '\n' ' ')"; fi
}

# The native oracle.
mkdir -p "$T/nat"
(cd "$T/nat" && _envi timeout 60 "$T/dump.nat" > "$T/nat.dump" 2>&1) || true
(cd "$T/nat" && _envi timeout 60 "$T/look.nat" > "$T/nat.look" 2>&1) || true
cmp -s "$T/nat.dump" "$T/want.blk" || bad "oracle: the native env_block is not the environment env -i made ($(wc -c < "$T/nat.dump") B)"
cmp -s "$T/nat.look" "$T/want.look" || bad "oracle: the native getenv lines differ: $(diff "$T/want.look" "$T/nat.look" | grep '^[<>]' | head -3 | tr '\n' ' ')"

# E1-E3 — the x86_64 cxvm.
_linux_leg x86 "$VM"

# E4 — an old guest's own /proc open on a Linux host still reads the host environment.
mkdir -p "$T/e4"
rc=0; (cd "$T/e4" && env -i CY_OLD=1 timeout 60 "$VM" < "$T/oldproc.cyx" > "$T/e4.out" 2>&1) || rc=$?
if [ "$rc" = 0 ] && [ "$(od -An -c "$T/e4.out" | tr -d ' \n')" = 'CY_OLD=1\0' ]; then
    ok "E4: an old guest's open of /proc/self/environ on the x86_64 cxvm reads the host's environment (the rule is off on Linux)"
else bad "E4: an old guest's /proc/self/environ read on the x86_64 cxvm: exit $rc, '$(od -An -c "$T/e4.out" | tr -d ' \n' | head -c 80)' (want CY_OLD=1\\0)"; fi

# E5 — an aarch64 cxvm under qemu.
if ! command -v qemu-aarch64 > /dev/null 2>&1; then
    echo "  SKIP: E5 — qemu-aarch64 not installed (pi runs the repro in scripts/cross-os-selfhost.sh's cx leg)"
    skip=$((skip + 3))
elif ! _build "$T/cycc_a64" src/main_aarch64.cyr; then bad "E5: cannot build the aarch64 cross compiler"
elif ! "$T/cycc_a64" < programs/cxvm.cyr > "$T/cxvm_a64" 2> "$T/cxvm_a64.err" || [ ! -s "$T/cxvm_a64" ]; then
    bad "E5: the aarch64 cross compiler does not build cxvm: $(grep -m1 '^error' "$T/cxvm_a64.err")"
else
    chmod +x "$T/cxvm_a64"
    _linux_leg aarch64 qemu-aarch64 "$T/cxvm_a64"
fi

# E6-E11 — a PE cxvm under wine.
# _wine [VAR=VAL...] PROG ARGS... — PROG with VAR=VAL set, under wine's settings; the private prefix and
# wine's own HOME are exported below, before the first wine call (the last thing this gate runs).
_wine() { env LANG=C.UTF-8 WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' "$@"; }
if ! command -v wine > /dev/null 2>&1; then
    echo "  SKIP: E6-E11 — wine not installed (cass runs the repro and a planted C:\\proc for real)"
    skip=$((skip + 8))
elif ! _build "$T/cycc_win" src/main_win.cyr; then bad "E6-E11: cannot build the PE cross compiler from src/main_win.cyr"
else
    "$T/cycc_win" < programs/cxvm.cyr > "$T/cxvm.exe" 2> "$T/cxvm_pe.err" || true
    # The premise probe: how many entries with an empty name this process's block holds.
    cat > "$T/weq.cyr" <<'EOF'
var k32 = syscall(0xF013, "kernel32.dll");
var ges = syscall(0xF014, k32, "GetEnvironmentStringsW");
var w = callptr(ges);
var u = 0;
var eq = 0;
while (load16(w + u * 2) != 0) {
    if (load16(w + u * 2) == 61) { eq = eq + 1; }
    while (load16(w + u * 2) != 0) { u = u + 1; }
    u = u + 1;
}
syscall(60, eq);
EOF
    "$T/cycc_win" < "$T/weq.cyr" > "$T/weq.exe" 2> "$T/weq.err" || true
    if [ ! -s "$T/cxvm.exe" ]; then bad "E6-E11: the PE cross compiler does not build cxvm: $(grep -m1 '^error' "$T/cxvm_pe.err")"
    elif [ ! -s "$T/weq.exe" ]; then bad "E7: the PE premise probe does not build: $(grep -m1 '^error' "$T/weq.err")"
    else
        export WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache"
        mkdir -p "$WHM" "$T/w/proc/self"
        cp "$T/cxvm.exe" "$T/weq.exe" "$T/repro.cyx" "$T/look.cyx" "$T/procpath.cyx" "$T/procwin.cyx" "$T/w/"
        printf 'CY_REL=1\000' > "$T/w/proc/self/environ"
        rc=0; (cd "$T/w" && _wine timeout 180 wine cxvm.exe < repro.cyx > "$T/e6r.out" 2>&1) || rc=$?
        if [ "$rc" = 4 ]; then ok "E6: the filed repro on the PE cxvm exits 4: env_block and getenv(\"PATH\") answer; path_which(\"sh\") is 0 (a6: Linux's PATH rules, and a Windows PATH holds no /-absolute entry)"
        else bad "E6: the filed repro on the PE cxvm exits $rc, want 4 (1 = no env_block, 2 = PATH unset) $(head -c 160 "$T/e6r.out")"; fi
        rc=0; (cd "$T/w" && _wine CY_A=1 CY_EMPTY= CY_U8='café 日' CY_EQ='x=y' CY_PREFIX=1 \
            CY_BIG="$(head -c 20000 /dev/zero | tr '\0' x)END" CY_LAST=last timeout 180 wine cxvm.exe < look.cyx \
            > "$T/e6l.out" 2>&1) || rc=$?
        sed 's/^cy_a <unset>$/cy_a [1]/; s/^CY_BIG .*/CY_BIG [len=20003 ...END]/' "$T/want.look" > "$T/want_w.look"
        if [ "$rc" = 0 ] && cmp -s "$T/e6l.out" "$T/want_w.look"; then
            ok "E6: getenv on the PE cxvm looks a name up as Windows does (cy_a finds CY_A) and answers empty / unset / UTF-8 / '=' values as on Linux"
        else bad "E6: getenv on the PE cxvm (exit $rc) differs: $(diff "$T/want_w.look" "$T/e6l.out" | grep '^[<>]' | head -4 | tr '\n' ' ')"; fi
        # E7: started by cmd.exe, which hands its child a block carrying `=Z:=Z:\…` (its working directory).
        weq=0; (cd "$T/w" && _wine timeout 180 wine cmd /c weq.exe > /dev/null 2>&1) || weq=$?
        rc=0; (cd "$T/w" && _wine timeout 180 wine cmd /c 'cxvm.exe < look.cyx' > "$T/e7.out" 2>&1) || rc=$?
        if [ "$weq" -lt 1 ]; then bad "E7: the premise failed — cmd.exe's child holds $weq entries with an empty name (want at least 1)"
        elif [ "$rc" = 0 ] && grep -q '^block every entry named' "$T/e7.out"; then
            ok "E7: under cmd.exe (its child's block holds $weq '=X:' entries) the guest's block holds no entry with an empty name"
        else bad "E7: the guest's block under cmd.exe (exit $rc): $(tr -d '\r' < "$T/e7.out" | grep '^block' || echo 'no block line')"; fi
        # The absolute controls' directory, C:\cy_ctl on the private prefix's C: (its drive_c, made by the
        # first wine call, E6). Never a $T path: with TMPDIR unset $T is under /tmp, and a Windows host's
        # cxvm refuses /tmp (6.7.20's a11) — E8 / E9 read RED there (the w3cx review). CHANGELOG [6.7.20]
        if [ -d "$WP/drive_c" ]; then
            mkdir -p "$WP/drive_c/cy_ctl/proc/self"
            printf 'CY_CTL=1\000' > "$WP/drive_c/cy_ctl/proc/self/environ"
        fi
        # E8: the /proc rule, with a relative proc/ and an absolute C:/cy_ctl/proc/ as the controls.
        rc=0; (cd "$T/w" && _wine CY_DIR=C:/cy_ctl timeout 180 wine cxvm.exe < procpath.cyx > "$T/e8.out" 2>&1) || rc=$?
        if [ "$rc" = 0 ] && grep -q '^procpath bad=0x0000' "$T/e8.out"; then
            ok "E8: on the PE cxvm every resolved path naming /proc answers -2 without reaching the host; relative proc/ and C:/cy_ctl/proc/ do reach it"
        else bad "E8: the /proc rule on the PE cxvm (exit $rc): $(tr -d '\r' < "$T/e8.out" | head -c 120)"; fi
        # E9: the spellings Windows resolves to <drive>:\proc, with Z:proc/, PROC/ and C:/cy_ctl/PROC/ as the controls.
        rc=0; (cd "$T/w" && _wine CY_DIR=C:/cy_ctl timeout 180 wine cxvm.exe < procwin.cyx > "$T/e9.out" 2>&1) || rc=$?
        if [ "$rc" = 0 ] && grep -q '^procwin bad=0x000000' "$T/e9.out"; then
            ok "E9: on the PE cxvm every spelling Windows resolves to <drive>:\\proc answers -2 (case, \\, .., a trailing dot, a drive, \\\\?\\, \\\\.\\, \\??\\); Z:proc/, PROC/ and C:/cy_ctl/PROC/ reach the host"
        else bad "E9: the Windows reading of /proc on the PE cxvm (exit $rc): $(tr -d '\r' < "$T/e9.out" | head -c 120)"; fi
        # E10: the plant on wine's C: (the prefix's drive_c), the working directory there.
        DC="$WP/drive_c"
        if [ ! -d "$DC" ]; then bad "E10: the wine prefix has no drive_c ($DC)"
        else
            mkdir -p "$DC/cy_e10" "$DC/proc/self"
            printf 'PATH=C:\\planted\000' > "$DC/proc/self/environ"
            cp "$T/cxvm.exe" "$T/plantc.cyx" "$DC/cy_e10/"
            rc=0; (cd "$DC/cy_e10" && _wine timeout 180 wine cxvm.exe < plantc.cyx > "$T/e10.out" 2>&1) || rc=$?
            if [ "$rc" = 0 ] && grep -q '^plantc bad=0x00' "$T/e10.out"; then
                ok "E10: with C:\\proc\\self\\environ planted on wine's C: and the working directory there, no spelling reads it and the served environment is not the plant"
            else bad "E10: the C: plant on the PE cxvm (exit $rc): $(tr -d '\r' < "$T/e10.out" | head -c 120)"; fi
        fi
        # E11 (a6): path_which on a Windows host. The working directory is C:\cy_e11, and a runnable `sh`
        # and `sh.exe` lie wherever a Windows entry or a fragment of one lands. WINEDEBUG=trace+file prints
        # each NT name a host file call resolves to a file (`get_nt_and_unix_names … unix "<the file>"`),
        # so a plant's Unix path in a trace is a host stat / open / access that reached it.
        if [ ! -d "$DC" ]; then bad "E11 (a): the wine prefix has no drive_c ($DC)"; bad "E11 (b): not run without drive_c"
        else
            E11D="$DC/cy_e11"
            mkdir -p "$E11D/C" "$DC/cy_pwa" "$DC/cy_pwb" "$DC/cy_pwa;C"
            for _p in cy_pwa cy_pwb 'cy_pwa;C' cy_e11/C; do printf 'MZ' > "$DC/$_p/sh"; printf 'MZ' > "$DC/$_p/sh.exe"; done
            cp "$T/cxvm.exe" "$T/pwwin.cyx" "$T/pwserve.cyx" "$E11D/"
            _plant_re='(dosdevices/c:|drive_c)/(cy_pwa|cy_pwb|cy_pwa;C|cy_e11/C)/sh'
            # (a) what the PE cxvm serves: access reaches each plant by the guest path a fragment gives it;
            # stat, fork, execve and execveat answer -38. Its trace is the control: it names the three plants.
            rc=0; (cd "$E11D" && _wine WINEDEBUG=trace+file timeout 180 wine cmd /c 'cxvm.exe < pwserve.cyx' \
                > "$T/e11a.out" 2> "$T/e11a.tr") || rc=$?
            _seen=0
            for _p in 'cy_pwb/sh"' 'cy_pwa;C/sh"' 'cy_e11/C/sh"'; do
                grep -E '(dosdevices/c:|drive_c)/' "$T/e11a.tr" | grep -qF "$_p" && _seen=$((_seen + 1))
            done
            if [ "$rc" = 0 ] && grep -q '^pwserve bad=0x00' "$T/e11a.out" && [ "$_seen" = 3 ]; then
                ok "E11 (a): the PE cxvm serves access (it reaches C:\\cy_pwb\\sh by /cy_pwb/sh, C:\\cy_pwa;C\\sh by /cy_pwa;C/sh, the cwd's C\\sh by C/sh — the trace names all 3) and answers stat, fork, execve and execveat -38"
            else bad "E11 (a): what the PE cxvm serves (exit $rc): $(tr -d '\r' < "$T/e11a.out" | head -c 80); the trace names $_seen of the 3 plants (want 3)"; fi
            # (b) three Windows-shaped PATHs: path_which("sh") is 0 and no host file call reaches a plant.
            _e11b=0
            for _k in 1 2 3; do
                case $_k in
                    1) _set='set PATH=C:\cy_pwa;C:\cy_pwb'; _want='pwwin name=PATH value=C:\cy_pwa;C:\cy_pwb which=0' ;;
                    2) _set='set PATH=C:/cy_pwa;C:/cy_pwb'; _want='pwwin name=PATH value=C:/cy_pwa;C:/cy_pwb which=0' ;;
                    3) _set='set Path=C:/cy_pwa;C:/cy_pwb'; _want='pwwin name=Path value=C:/cy_pwa;C:/cy_pwb which=0' ;;
                esac
                rc=0; (cd "$E11D" && _wine WINEDEBUG=trace+file timeout 180 wine cmd /c "$_set&& cxvm.exe < pwwin.cyx" \
                    > "$T/e11b$_k.out" 2> "$T/e11b$_k.tr") || rc=$?
                _got=$(tr -d '\r' < "$T/e11b$_k.out" | grep '^pwwin ' || true)
                _hits=$(grep -cE "$_plant_re" "$T/e11b$_k.tr" || true)
                if [ "$rc" != 0 ] || [ "$_got" != "$_want" ] || [ "$_hits" != 0 ]; then
                    echo "    E11 (b) $_k: exit $rc, '$_got' (want '$_want'), $_hits trace line(s) reach a plant"
                    grep -E "$_plant_re" "$T/e11b$_k.tr" | head -3 | cut -c1-200 | sed 's/^/      /'
                    _e11b=1
                fi
            done
            if [ "$_e11b" = 0 ]; then
                ok "E11 (b): with PATH=C:\\cy_pwa;C:\\cy_pwb, PATH=C:/cy_pwa;C:/cy_pwb and Path=C:/cy_pwa;C:/cy_pwb a guest's path_which(\"sh\") is 0 (a6: Linux's PATH rules) and no host file call reaches a planted sh"
            else bad "E11 (b): a Windows-shaped PATH made path_which answer, or a host call reached a plant (above)"; fi
        fi
    fi
fi

WANT=$((15 - skip))
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail row(s) red, $pass green"; exit 1; fi
if [ "$pass" -ne "$WANT" ]; then echo "FAIL: $G — $pass rows ran, want $WANT (a row stopped running)"; exit 1; fi
echo "PASS: $G — $pass/$WANT rows ($skip named SKIP): a cx guest's env_block and getenv answer cxvm's own environment — exactly the host's on Linux (x86_64 and aarch64), as the host looks a name up on Windows, its '=X:' records left out — off Linux a guest path naming /proc never reaches the host, and on Windows a guest's path_which keeps Linux's PATH rules and answers 0 with no host call reaching a plant (a6)"
exit 0
