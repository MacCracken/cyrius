#!/bin/sh
# 6.6.10: the PE "unrouted literal syscall" warning names the NUMBER, its ARITY and the
# SITE. It was one 1,471-byte line — "warning: syscall(n, ...) on CYRIUS_TARGET_WIN=1
# routes n=0,1,2,..." — repeated verbatim for every site and naming none of them, so the
# warnings left in a PE compiler build (7 of them) could not be attributed to a call.
# Now: `warning:<file>:<line>:<col>: syscall N with K argument(s) is not routed ...`,
# the column at the call's `syscall` token, and the routed-number list as a note printed
# ONCE per compile. CHANGELOG [6.6.10]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: pe_unrouted_warning_names_site: no build/cycc"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pe_unrouted_warning_names_site: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT

fail=0
bad() { echo "FAIL: pe_unrouted_warning_names_site: $*"; fail=1; }

# 6.6.20: the PE compiler's own build (install.sh's cycc_win recipe) does not warn at READFILE's
# three openat shims in src/frontend/lex/readfile.cyr. Each is the `else` arm of `if (SYS_OPEN == 2)`,
# dead in a PE compiler (main_win.cyr: SYS_OPEN = 2), and its 4-argument open is not a PE
# route, so every cycc_win build printed three "not routed" warnings for calls that cannot run
# — noise that buries a real one. They are compiled out under CYRIUS_TARGET_WIN.
( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < src/main_win.cyr > "$D/cycc_win" 2> "$D/cw.err" ) \
    || bad "the PE compiler (CYRIUS_TARGET_WIN=1, src/main_win.cyr) did not build:"
[ -s "$D/cycc_win" ] || bad "the PE compiler build produced no binary"
# Any file of src/frontend/lex/: 6.7.20 split lex.cyr (the shims are in readfile.cyr), and a row naming one file
# reads 0 once its sites move. CHANGELOG [6.7.20]
nlex=$(grep -c '^warning:src/frontend/lex/[a-z_/]*\.cyr:[0-9]*:[0-9]*: syscall [0-9]* with [0-9]* argument(s) is not routed' "$D/cw.err" || true)
[ "$nlex" = 0 ] || { bad "the cycc_win build warns $nlex unrouted syscall(s) in src/frontend/lex/:"; grep '^warning:src/frontend/lex/' "$D/cw.err" | head -c 400; echo; }
# Anti-vacuous: the sub.cyr rows below run the SAME compiler and require it to warn at two real
# unrouted sites, so a compiler that stopped warning altogether cannot pass this row with them.

# Two unrouted sites in an INCLUDED file (so the file name is not <source>): an unknown
# number (12, brk), and a routed number at the wrong arity (2, open, with 4 arguments).
printf '# line 1\nfn z(p): i64 {\n    var a = syscall(12, 0);\n    if (p == 1) { a = a + syscall(2, 1, 2, 3, 4); }\n    return a;\n}\n' > "$D/sub.cyr"
printf 'include "sub.cyr"\nvar r = z(1);\nsyscall(60, 0);\n' > "$D/m.cyr"
( cd "$D" && CYRIUS_TARGET_WIN=1 "$CC" < m.cyr > m.exe 2> m.err ) || bad "PE compile failed:"
grep -q '^warning:sub.cyr:3:13: syscall 12 with 1 argument(s) is not routed on CYRIUS_TARGET_WIN=1' "$D/m.err" \
    || { bad "site 1 (sub.cyr:3:13, syscall 12, 1 arg) not named:"; head -c 400 "$D/m.err"; echo; }
grep -q '^warning:sub.cyr:4:27: syscall 2 with 4 argument(s) is not routed on CYRIUS_TARGET_WIN=1' "$D/m.err" \
    || { bad "site 2 (sub.cyr:4:27, syscall 2, 4 args) not named:"; head -c 400 "$D/m.err"; echo; }
n=$(grep -c '^  note: CYRIUS_TARGET_WIN=1 routes' "$D/m.err")
[ "$n" = 1 ] || bad "the routed-number note printed $n times, want once per compile"
# Every warning starts a line (the note's length includes its newline).
w=$(grep -o 'warning:sub.cyr' "$D/m.err" | wc -l)
l=$(grep -c '^warning:sub.cyr' "$D/m.err")
[ "$w" = 2 ] && [ "$l" = 2 ] || bad "$w site warnings, $l at a line start — want 2 and 2"

# 6.6.20: munmap (11) at argc 3 is ROUTED (kernel32!VirtualFree, EMUNMAP_PE) — the note lists it
# and a literal call draws NO warning. Before 6.6.20 it was unrouted: every PE build of
# lib/freelist.cyr warned at both munmap sites and the call returned -38, leaking the mapping.
# The negative row is what catches a lost LITERAL arm (a `_pe_route_lit` row): the unrouted-literal
# fallback runs the runtime switch, which routes 11 too, so behaviour alone cannot see it.
grep '^  note: CYRIUS_TARGET_WIN=1 routes' "$D/m.err" | grep -q 'n=0,1,2,3,8,9,11,35,' \
    || bad "the routed-number note does not list 11 (munmap)"
printf 'fn u(p): i64 { return syscall(11, p, 4096); }\nvar r = u(0);\nsyscall(60, 0);\n' > "$D/mu.cyr"
( cd "$D" && CYRIUS_TARGET_WIN=1 "$CC" < mu.cyr > mu.exe 2> mu.err ) || bad "PE compile of the munmap probe failed:"
[ -s "$D/mu.exe" ] || bad "PE compile of the munmap probe produced no binary"
if grep -q 'syscall 11 with' "$D/mu.err"; then
    bad "a literal syscall(11, p, len) still warns as unrouted on PE:"; head -c 300 "$D/mu.err"; echo
fi

# 6.6.20: the PE COMPILER's own build warns only where a call is really unrouted. Built with
# install.sh's cycc_win recipe (src/main_win.cyr through `CYRIUS_TARGET_WIN=1 build/cycc`); the
# warnings are the source's, so the tarball's two-step build prints the same ones. runtime.cyr's
# CYRIUS_SYMS openat shim is the `SYS_OPEN != 2` arm, dead in a PE compiler (main_win.cyr:
# SYS_OPEN = 2), and is compiled out under CYRIUS_TARGET_WIN; lex/pp/pass.cyr's munmap of its 24 MB
# preprocessor buffer is routed (VirtualFree) and now frees it. Before 6.6.20 both warned in
# every PE compiler build. Built once per run: a row that already made "$D/cycc_win" and its
# stderr "$D/cw.err" is reused.
if [ ! -s "$D/cycc_win" ]; then
    ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < src/main_win.cyr > "$D/cycc_win" 2> "$D/cw.err" ) \
        || bad "the PE compiler (CYRIUS_TARGET_WIN=1, src/main_win.cyr) did not build:"
fi
[ -s "$D/cycc_win" ] || bad "the PE compiler build produced no binary"
for f in runtime.cyr lex/pp/pass.cyr; do
    if grep -q "^warning:src/[a-z/]*/$f:[0-9]*:[0-9]*: syscall [0-9]* with [0-9]* argument(s) is not routed" "$D/cw.err"; then
        bad "the PE compiler build still warns an unrouted syscall in $f:"; grep "/$f:" "$D/cw.err" | head -c 300; echo
    fi
done

# 6.7.9: the stdlib's Windows stubs issue no unrouted syscall. lib/syscalls_windows.cyr's sys_brk
# and lib/mmap.cyr's cyr_mprotect returned -38 on PE through a raw syscall(12) / syscall(10) that
# no PE route takes, so EVERY PE build that included lib/syscalls.cyr warned at sys_brk, and every
# one that included lib/mmap.cyr (lib/freelist.cyr and lib/thread.cyr pull it in) at cyr_mprotect —
# called or not: a standing false warning that teaches a user to ignore the real ones. Both return
# the -38 themselves now (measured under wine 11.19: -38 from each, before and after). A PE build
# of the four modules that CALLS both stubs warns at nothing; the sub.cyr rows above are its
# anti-vacuous half (the same compiler warns at real unrouted sites).
# Mutants (2026-10-11): sys_brk's body back to `syscall(SYS_BRK, addr)`; cyr_mprotect's
# CYRIUS_TARGET_WIN arm dropped; the arm kept but the syscall(10) arm no longer guarded by
# `#ifndef CYRIUS_TARGET_WIN` (a dead raw call still warns) — each fails this row by name.
printf 'include "lib/syscalls.cyr"\ninclude "lib/mmap.cyr"\ninclude "lib/freelist.cyr"\ninclude "lib/thread.cyr"\nvar r = sys_brk(0) + cyr_mprotect(0, 4096, 0);\nsyscall(60, 0 - r);\n' > "$D/st.cyr"
( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$D/st.cyr" > "$D/st.exe" 2> "$D/st.err" ) \
    || { bad "PE compile of the stdlib-stub probe (syscalls + mmap + freelist + thread) failed:"; head -c 400 "$D/st.err"; echo; }
[ -s "$D/st.exe" ] || bad "PE compile of the stdlib-stub probe produced no binary"
if grep -q 'is not routed' "$D/st.err"; then
    bad "a PE build of lib/syscalls.cyr + mmap + freelist + thread warns an unrouted syscall (a stub that issues a raw call):"
    grep 'is not routed' "$D/st.err" | cut -c1-160
fi

# 6.7.16: a REFUSED call draws its error alone. `syscall(60 0);` (no `,`) stops at the `0`, so the arity the two
# routing warnings judge is unknown: the literal arm warned "syscall 60 with 0 argument(s) is not routed" at 1:1 (its
# walk back to the `syscall` token found no `)`) and the non-literal arm "no Windows-routable syscall of this arity" —
# an invented warning after the one error, at the file's first column. Met beside
# issues/archived/2026-10-20-zone-replay-last-entry-latch-swallows-first-statement-error.md. Mutant: either arm's `_panic` check
# dropped — RF1 / RF2 or RF3 red. RF4 (control): a valid non-literal call at an arity no route takes still warns.
rf() {
    printf '%b' "$2" > "$D/rf.cyr"
    _rc=0; ( cd "$D" && CYRIUS_TARGET_WIN=1 "$CC" < rf.cyr > rf.exe 2> rf.err ) || _rc=$?
    _e=$(grep -c '^error' "$D/rf.err" || true); _w=$(grep -c '^warning' "$D/rf.err" || true)
    if [ "$_rc" = 0 ] || [ "$_e" != 1 ] || [ "$_w" != 0 ] || ! grep -q "^error:<source>:$3: expected ')', got number 0" "$D/rf.err"; then
        bad "$1: a refused call: rc $_rc, $_e error(s) + $_w warning(s), want the $3 error alone:"; grep '^error\|^warning' "$D/rf.err" | cut -c1-160
    fi
}
rf RF1 'syscall(60 0);\nsyscall(60, 2);\n' 1:12
rf RF2 'syscall(7 0);\nsyscall(60, 2);\n' 1:11
rf RF3 'var n = 60;\nsyscall(n 0);\nsyscall(60, 2);\n' 2:11
printf 'var n = 7;\nvar r = syscall(n, 1, 2, 3, 4, 5);\nsyscall(60, 0);\n' > "$D/rf4.cyr"
( cd "$D" && CYRIUS_TARGET_WIN=1 "$CC" < rf4.cyr > rf4.exe 2> rf4.err ) || bad "RF4: the valid non-literal call did not compile"
grep -q '^warning:<source>:2:9: syscall(<non-literal number>, ...) with 5 argument(s) has no Windows-routable syscall of this arity' "$D/rf4.err" \
    || { bad "RF4: a valid non-literal call at an unrouted arity no longer warns at its site:"; head -c 300 "$D/rf4.err"; echo; }
# 6.7.16: the non-literal warning names its site and arity, once per site, as the literal one does since 6.6.10 — it
# was a bare `warning: syscall(<non-literal number>, ...)` line naming neither, printed once per parse of a generic
# body (RF5: 4 bare lines for 3 sites; met beside RF1-RF3). Mutant: `_pe_warn_dyn`'s `_warn_seen` dropped — RF5 red.
printf 'fn z(n): i64 { return syscall(n, 1, 2, 3, 4, 5); }\nfn y(n): i64 {\n    return syscall(n, 1, 2, 3, 4, 5) + syscall(n, 1, 2, 3, 4, 5, 6);\n}\nfn gg<T>(n: T): i64 { return syscall(n, 1, 2, 3, 4, 5); }\nvar r = z(1) + y(2) + gg(3) + gg<i32>(4);\nsyscall(60, 0);\n' > "$D/rf5.cyr"
( cd "$D" && CYRIUS_TARGET_WIN=1 "$CC" < rf5.cyr > rf5.exe 2> rf5.err ) || bad "RF5: the non-literal calls did not compile"
_rf5=$(grep '^warning' "$D/rf5.err" | sed 's/: syscall(<non-literal number>, ...) with 5 argument(s) has no Windows-routable syscall of this arity.*//' | tr '\n' ' ')
[ "$_rf5" = "warning:<source>:1:23 warning:<source>:3:12 warning:<source>:5:30 " ] \
    || { bad "RF5: want one sited warning per non-literal call (1:23 3:12 5:30), got: $_rf5"; }

# 6.7.20: a PE build of lib/regression.cyr warns at nothing. Its pipe pumps waited in poll(2) and
# its deadline loops slept in a raw `syscall(7, 0, 0, ms)` — syscall 7, which no PE route takes —
# and regression_network_probe opened its socket with a raw socket() (syscall 41, unrouted too),
# so every PE build that included the module warned four times, and on Windows each call answered
# -38: a timed pipe read returned 0 with bytes waiting, the probe 0 for every port
# (issues/archived/2026-12-11-regression-pipe-timeouts-return-at-once-on-windows.md). The build is the
# file the issue names, tests/tcyr/crossos/regression_capture_exclusive.tcyr; the sub.cyr rows
# above are its anti-vacuous half. tests/tcyr/crossos/regression_pipe_timeout_drain.tcyr runs the
# Windows behaviour (wine, cass).
# Mutants (6.7.20): _regression_poll_fd's raw poll (net.cyr's wait since 6.8.3) not under `#ifndef CYRIUS_TARGET_WIN`;
# _regression_kill_tree's sleep back to `syscall(7, 0, 0, 10)`; the probe's socket back to
# `syscall(41, 2, 1, 0)` — each turns this row red at its line.
( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < tests/tcyr/crossos/regression_capture_exclusive.tcyr > "$D/rg.exe" 2> "$D/rg.err" ) \
    || { bad "PE compile of tests/tcyr/crossos/regression_capture_exclusive.tcyr failed:"; head -c 400 "$D/rg.err"; echo; }
[ -s "$D/rg.exe" ] || bad "PE compile of regression_capture_exclusive.tcyr produced no binary"
if grep -q 'is not routed' "$D/rg.err"; then
    bad "a PE build of lib/regression.cyr (regression_capture_exclusive.tcyr) warns an unrouted syscall:"
    grep 'is not routed' "$D/rg.err" | cut -c1-160
fi

# 6.7.20: a PE build of lib/fdlopen.cyr + lib/dynlib.cyr warns at nothing. The two ELF loaders made six
# raw syscalls no PE route takes — fdlopen_helper_available's stat (4), _fdlopen_mmap_elf_v's fstat
# (5) and mprotect (10), _fdlopen_verify_trusted's lstat (6), dynlib_open's fstat (5),
# dynlib_bootstrap_tls's arch_prctl (158) — so every PE build that linked them (sandhi's TLS path
# does) warned six times, called or not. Each fn now declines on PE with its body compiled out, at
# the value the -38 produced (issues/archived/2026-11-11-fdlopen-dynlib-raw-syscalls-warn-on-every-pe-build.md).
# The program is the filing's (its stdlib list prepended as `cyrius build` does) plus a call to each
# of the other four fns; the sub.cyr rows above are its anti-vacuous half.
# tests/tcyr/crossos/fdlopen_dynlib_decline.tcyr runs the PE values (wine, cass).
# Mutants (6.7.20): any one of the five `#ifdef CYRIUS_TARGET_WIN` arms turned back into a bare
# early return (the body compiled again) — this row red naming that file:line.
{
    for m in syscalls string alloc str fmt io vec fdlopen dynlib; do printf 'include "lib/%s.cyr"\n' "$m"; done
    printf 'fn main(): i64 {\n    alloc_init();\n    var h = dynlib_open("libnothing.so");\n'
    printf '    var info = alloc(256);\n    var s = fdlopen_helper_available() + _fdlopen_verify_trusted("x")\n'
    printf '        + _fdlopen_mmap_elf("x", info) + dynlib_bootstrap_tls();\n'
    printf '    if (h == 0 && s == 0 - 1) { return 0; }\n    return 1;\n}\n\nvar r = main();\nsys_exit_group(r);\n'
} > "$D/fd.cyr"
( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$D/fd.cyr" > "$D/fd.exe" 2> "$D/fd.err" ) \
    || { bad "PE compile of the fdlopen + dynlib program failed:"; head -c 400 "$D/fd.err"; echo; }
[ -s "$D/fd.exe" ] || bad "PE compile of the fdlopen + dynlib program produced no binary"
if grep -q 'is not routed' "$D/fd.err"; then
    bad "a PE build of lib/fdlopen.cyr + lib/dynlib.cyr warns an unrouted syscall:"
    grep 'is not routed' "$D/fd.err" | cut -c1-160
fi

[ "$fail" = 0 ] || exit 1
echo "PASS: PE unrouted-syscall warning names n, its arity and <file>:<line>:<col>; the routed list is one note (6.6.10); a literal munmap is routed, unwarned, and the PE compiler build warns at neither runtime.cyr nor lex/pp/pass.cyr (6.6.20); the stdlib's sys_brk / cyr_mprotect stubs warn at nothing (6.7.9); a refused call warns at nothing (6.7.16); a PE build of lib/regression.cyr, or of lib/fdlopen.cyr + lib/dynlib.cyr, warns at nothing (6.7.20)"
