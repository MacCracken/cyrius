#!/bin/sh
# build_config_windows_arm.sh — 6.6.17 (P1 item 1, the PE arm). On Windows the resolved `[build]
# dce` reaches the compiler, and the flags the POSIX arm puts in argv (`--strict`,
# `--allow-undef`, `--syntax-only`) go on cycc.exe's command line.
#
# WHY: Win32 has no fork/execve, so compile()'s Windows arm hands `cmd /s /c "cc" < src > out` to
# CreateProcessW — and that arm passed NEITHER: no CYRIUS_DCE in the child's environment (POSIX
# appends it to envp), no `--strict` on the command line (POSIX puts it in argv). `[build] dce`
# would have been inert on cyrius.exe. (`--strict`, and `[build] strict` since 6.7.19, refuse one
# public fn defined in two files — see build_config_precedence.sh; through 6.7.18 it did nothing.)
#
# HOW: a STUB compiler (a PE program standing in for cycc.exe) writes the command line it was
# started with (GetCommandLineW) and the CYRIUS_DCE it inherited (GetEnvironmentVariableA) to a
# log; the tree's cyrius.exe runs it under a PRIVATE wine prefix.
#   axis 1  [build] dce = true + `cyrius build --strict` -> the stub sees `--strict` and
#           CYRIUS_DCE=1.
#   axis 2  (anti-vacuous) a plain build -> no `--strict` / `--allow-undef` / `--syntax-only`,
#           CYRIUS_DCE=$DEF, the default; `dce = false` -> CYRIUS_DCE=0 (6.8.6: always the resolved value).
#   axis 3  `cyrius lint f.cyr` -> its syntax pre-pass hands cycc.exe `--allow-undef` and
#           `--syntax-only`, as the POSIX argv does (6.6.17 review: the PE arm dropped both).
#   axis 4  `cyrius distlib` on cyrius.exe REFUSES by name before any compile, and writes no
#           sidecar. ⚠ 6.6.18 (D4): this axis read "the bundle self-check hands cycc.exe
#           `--allow-undef` only", reached through the one path that let a non-x86-Linux CLI
#           finish distlib — a snapshot-less run, where the verify was SKIPPED and the sidecar
#           published unverified. The verify is the sidecar's only authority now, so that path
#           refuses ("no stdlib snapshot"), and with a snapshot the 6.6.11 per-target refusal
#           applies; the self-check is unreachable on PE. `--allow-undef` on the PE arm is
#           still pinned by axis 3 (lint's pre-pass).
#   axis 6  (6.7.8, C2-7) `--bounds` -> the stub sees CYRIUS_BOUNDS=1; `[build] bounds = false` -> 0
#           (a manifest false must beat the entry's `#bounds`); axis 2 also asserts it unset.
#   axis 7  (6.7.8) the PE arm hands cycc.exe EVERY compiler flag the POSIX arm injects, from the same
#           list (`_cc_flag_inject`): `cyrius build --strict-pin --pie --bounds` -> CYRIUS_STRICT_PIN=1,
#           CYRIUS_PIE=1 and CYRIUS_BOUNDS=1 together; `cyrius fuzz --poison` -> CYRIUS_POISON=1. The arm
#           set only CYRIUS_DCE and CYRIUS_BOUNDS, so the other three never reached cycc.exe (the user's
#           decision, 2026-10-10: fix it). Axis 2 asserts all three unset on a plain build. The arm's
#           source is read by compile_flag_list.sh axes 4-6, which need no wine.
#           6.7.12 (D5, the user 2026-10-15): cycc.exe has no PIE mode, so `--pie` is now REFUSED by
#           name on the Windows CLI before anything compiles (axis 7b: rc 1, the error, the stub never
#           runs); axis 7 carries --strict-pin + --bounds. The arm still injects CYRIUS_PIE from the
#           shared list — unreachable from the Windows CLI.
#   axis 8  (6.7.21) `cyrius build --target=cx --strict --strict-pin --bounds` -> the stub, standing in for
#           cycc_cx.exe, sees `--strict`, CYRIUS_STRICT_PIN=1 and CYRIUS_BOUNDS=1; a plain --target=cx build
#           none of them. The cx compile had a PE arm of its own, which passed no flag at all; it is compile()'s since 6.8.2.
#           Mutation: that arm restored -> axis 8 RED (no --strict, strict_pin / bounds unset).
#   axis 9  (6.7.22) a -D value is checked on cyrius.exe: `-D AA=3` is warned and builds, `-D AA,BB` is
#           refused by name and the stub never runs.
#   axis 10 (6.8.2) a build that fails leaves the program that was there (cycc.exe wrote into it, and the failure
#           deleted it), one that works replaces it, and an output that cannot be replaced is named.
#   axis 11 (6.8.6) the program that `cyrius run`, `test` and `fuzz` start sees the shell's environment, not what
#           the CLI set for cycc.exe (`run --bounds` gave the program CYRIUS_BOUNDS=1). A real cycc.exe: the program runs.
#   axis 12 (6.8.6) `cyrius capacity` hands cycc.exe CYRIUS_DCE=0, whatever the shell and the manifest say: the arm has a
#           command line of its own (`_win_capacity_spawn`).
#   axis 13 (6.8.6) a shell with CYRIUS_TARGET_AGNOS=1 makes cycc.exe write an agnos program, though this CLI refuses
#           --agnos: `[build] fae` makes it a FAE file with the project's name, and `src\main.cyr` is the file
#           `src/main.cyr`. In a build for Windows the key does nothing and --no-fae beats CYRIUS_FAE=1. An entry two
#           folders deep with includes beside it: typed with `\`, with `.\` in front, or as a whole path with the
#           drive's letter in the other case, it is the file that `/` gives (the includes were `src\sub/bz.cyr`, the
#           entry `e.cyr`). The same where the project's root is a drive's own.
#   axis 14 (6.8.6) `--win` beats a format that the shell names (CYRIUS_TARGET_WIN=0, _AGNOS, _EFI, CYRIUS_MACHO,
#           CYRIUS_MACHO_ARM, CYRIUS_FAE): with _AGNOS it wrote an agnos ELF, with _WIN=0 a Linux one, rc 0. Without
#           --win the shell's format stands. `capacity --win` measures the same program under each of them.
# mutant: win_shell_format cbt/build.cyr compile "    _cc_win_format(winj);" => "" -> "axis 14"
# mutant: win_fae_silent cbt/build.cyr compile "    _fae_inject(winj, _win_target, source);" => "" -> "axis 13"
# mutant: win_fae_backslash cbt/fae.cyr _fae_entry "p = _fae_slashes(_cat2(src, \"\"));" => "" -> "axis 13"
# mutant: win_capacity_flag cbt/build.cyr _win_capacity_spawn "    _cc_flag_inject(inj);" => "" -> "axis 12"
# mutant: win_capacity_format cbt/build.cyr _win_capacity_spawn "    _cc_win_format(inj);" => "" -> "axis 14: capacity"
# mutant: win_dust_backslash src/backend/fae/dust.cyr _dust_path "if (load8(p + j) == 92) { store8(p + j, 47); }" => "" -> "axis 13: the entry with"
# mutant: win_drive_case cbt/fae.cyr _fae_fold "return c + 32;" => "return c;" -> "axis 13: the whole path"
# mutant: win_drive_root cbt/fae.cyr _fae_entry "if (load8(&cwd + n - 1) == 47) { n = n - 1; }" => "" -> "axis 13: the drive's own"
# mutant: win_env_left cbt/build.cyr compile "    _cc_own_err_end(w_own, wrc);\n    _cc_win_env_back(winj, wwas);\n" => "    _cc_own_err_end(w_own, wrc);\n" -> "axis 11: run --bounds"
# mutant: win_empty_lost cbt/build.cyr _cc_win_env_save "getenv(_cc_win_env_name(vec_get(inj, i)))" => "_win_getenv_alloc(_cc_win_env_name(vec_get(inj, i)))" -> "axis 11: run --bounds, CYRIUS_BOUNDS set and empty"
# mutant: win_build_in_place cbt/build.cyr compile "var w_out = _cbt_out_tmp_name(output);" => "var w_out = output;" -> "axis 10"
#   axis 5  (6.6.20, CBTB-08) an environment rung longer than 512 bytes is READ on cyrius.exe: a
#           719-byte CYRIUS_DEFINES beats `[build] defines = ["A"]` in `--print-config`, as on
#           POSIX. _cfg_env's PE arm read through a fixed 512-byte buffer, and a longer value was
#           no rung at all — the manifest's defines won silently. A short value is the control
#           (it proves the environment reaches cyrius.exe at all).
# wine is not hardware: the release gate's cass leg is the verification on real Windows.
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
. "$ROOT/tests/gates/gate.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: build_config_windows_arm: no compiler at $CC"; exit 77; }
command -v wine >/dev/null 2>&1 || { echo "SKIP: build_config_windows_arm: needs wine (exit 77: a SKIP, not a PASS)"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: build_config_windows_arm: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$W/wine"
trap '_wine_down "$WP"; rm -rf "$W"' EXIT
mkdir -p "$W/whome"
# wine's own HOME / XDG_CACHE_HOME stay under $W too: a fresh prefix writes $HOME/.cache.
export WINEPREFIX="$WP" HOME="$W/whome" XDG_CACHE_HOME="$W/whome/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
FAIL=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }

"$CC" < src/main_win.cyr > "$W/cc_win" 2>/dev/null && chmod +x "$W/cc_win" \
    || { echo "FAIL: build_config_windows_arm: could not build the PE cross compiler"; exit 1; }
mkdir -p "$W/home/bin" "$W/p/src"
"$W/cc_win" < cbt/cyrius.cyr > "$W/home/bin/cyrius.exe" 2>/dev/null && [ -s "$W/home/bin/cyrius.exe" ] \
    || { echo "FAIL: build_config_windows_arm: cbt/cyrius.cyr does not build for PE"; exit 1; }
wine cmd /c exit 0 > /dev/null 2>&1 || true            # create the prefix before winepath needs it
LOGW=$(winepath -w "$W/stub.log" 2>/dev/null)
[ -n "$LOGW" ] || { echo "FAIL: build_config_windows_arm: winepath could not map the log path"; exit 1; }
LOGC=$(printf '%s' "$LOGW" | sed 's/\\/\\\\/g')
cat > "$W/stub.cyr" <<CYR
include "lib/io.cyr"
fn main(): i64 {
    alloc_init();
    var out = alloc(9000);
    var o = 0;
    var cl = syscall(61446);                   # GetCommandLineW (UTF-16LE)
    var i = 0;
    while (o < 8000) {
        if (load8(cl + i) == 0 && load8(cl + i + 1) == 0) { break; }
        store8(out + o, load8(cl + i));
        o = o + 1;
        i = i + 2;
    }
    memcpy(out + o, "\ndce=", 5);
    o = o + 5;
    var eb = alloc(600);
    var n = syscall(0xF015, "CYRIUS_DCE", eb, 512);   # GetEnvironmentVariableA
    if (n == 0) { memcpy(out + o, "unset", 5); o = o + 5; }
    else { memcpy(out + o, eb, n); o = o + n; }
    memcpy(out + o, "\nbounds=", 8);
    o = o + 8;
    n = syscall(0xF015, "CYRIUS_BOUNDS", eb, 512);
    if (n == 0) { memcpy(out + o, "unset", 5); o = o + 5; }
    else { memcpy(out + o, eb, n); o = o + n; }
    memcpy(out + o, "\nstrict_pin=", 12);
    o = o + 12;
    n = syscall(0xF015, "CYRIUS_STRICT_PIN", eb, 512);
    if (n == 0) { memcpy(out + o, "unset", 5); o = o + 5; }
    else { memcpy(out + o, eb, n); o = o + n; }
    memcpy(out + o, "\npie=", 5);
    o = o + 5;
    n = syscall(0xF015, "CYRIUS_PIE", eb, 512);
    if (n == 0) { memcpy(out + o, "unset", 5); o = o + 5; }
    else { memcpy(out + o, eb, n); o = o + n; }
    memcpy(out + o, "\npoison=", 8);
    o = o + 8;
    n = syscall(0xF015, "CYRIUS_POISON", eb, 512);
    if (n == 0) { memcpy(out + o, "unset", 5); o = o + 5; }
    else { memcpy(out + o, eb, n); o = o + n; }
    store8(out + o, 10);
    o = o + 1;
    file_write_all("$LOGC", out, o);
    sys_write(1, "new", 3);
    n = syscall(0xF015, "STUB_FAILS", eb, 512);
    if (n != 0) { return 1; }
    return 0;
}
var r = main();
syscall(60, r);
CYR
"$W/cc_win" < "$W/stub.cyr" > "$W/home/bin/cycc.exe" 2> "$W/stub.err" && [ -s "$W/home/bin/cycc.exe" ] \
    || { echo "FAIL: build_config_windows_arm: the stub compiler does not build:"; tail -3 "$W/stub.err"; exit 1; }
printf 'fn main(): i64 { return 0; }\nvar r = main();\n' > "$W/p/src/main.cyr"
printf 'fn lib_fn(): i64 { return 1; }\n' > "$W/p/src/lib.cyr"
mkdir -p "$W/p/fuzz"
printf 'var x = 0;\n' > "$W/p/fuzz/h.fcyr"
run() {   # run <extra manifest lines> <verb> [args...]
    m=$1; shift
    printf '[package]\nname = "p"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p.exe"\n%b' "$m" > "$W/p/cyrius.cyml"
    rm -f "$W/stub.log"
    ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_STRICT -u CYRIUS_BOUNDS -u CYRIUS_STRICT_PIN -u CYRIUS_PIE -u CYRIUS_POISON CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 wine "$W/home/bin/cyrius.exe" "$@" ) > "$W/out" 2>&1 || true
    [ -f "$W/stub.log" ] || { fail "the stub compiler never ran: $(head -3 "$W/out" | tr '\n' ' ')"; return 1; }
    return 0
}
DEF=0   # the default of `dce`: what cycc.exe gets from a plain build
has_flag() { head -1 "$W/stub.log" | grep -q -- " $1"; }

if run 'dce = true\n' build --strict; then
    has_flag --strict || fail "axis 1: cyrius build --strict did not put --strict on cycc.exe's command line: $(head -1 "$W/stub.log")"
    grep -qx 'dce=1' "$W/stub.log" || fail "axis 1: [build] dce = true did not reach cycc.exe as CYRIUS_DCE=1: $(sed -n 2p "$W/stub.log")"
fi
if run 'dce = false\n' build; then
    grep -qx 'dce=0' "$W/stub.log" || fail "axis 1: [build] dce = false did not reach cycc.exe as CYRIUS_DCE=0: $(sed -n 2p "$W/stub.log")"
fi
[ "$FAIL" = 0 ] && echo "  ok axis 1: [build] dce and --strict reach cycc.exe (CYRIUS_DCE=1 in its environment, --strict on its command line)"
x=$FAIL
if run '' build; then
    has_flag --strict && fail "axis 2: --strict reached cycc.exe with no strict configured"
    has_flag --allow-undef && fail "axis 2: --allow-undef reached cycc.exe from a plain build"
    has_flag --syntax-only && fail "axis 2: --syntax-only reached cycc.exe from a plain build"
    grep -qx "dce=$DEF" "$W/stub.log" || fail "axis 2: a plain build did not hand cycc.exe CYRIUS_DCE=$DEF, the default: $(sed -n 2p "$W/stub.log")"
    grep -qx 'bounds=unset' "$W/stub.log" || fail "axis 2: CYRIUS_BOUNDS reached cycc.exe with no bounds configured: $(sed -n 3p "$W/stub.log")"
    for v in strict_pin pie poison; do
        grep -qx "$v=unset" "$W/stub.log" || fail "axis 2: $v reached cycc.exe from a plain build: $(grep "^$v=" "$W/stub.log")"
    done
fi
[ "$FAIL" = "$x" ] && echo "  ok axis 2: a plain build hands cycc.exe CYRIUS_DCE=$DEF and no --strict, --allow-undef, --syntax-only, CYRIUS_BOUNDS, CYRIUS_STRICT_PIN, CYRIUS_PIE or CYRIUS_POISON"
# axis 6 (6.7.8, C2-7): the bounds-checked mode crosses the PE arm as the POSIX arm injects it —
# `--bounds` as CYRIUS_BOUNDS=1, a manifest `false` as CYRIUS_BOUNDS=0 (it must beat the entry's
# `#bounds` line, cycc's lowest rung).
x=$FAIL
if run '' build --bounds; then
    grep -qx 'bounds=1' "$W/stub.log" || fail "axis 6: cyrius build --bounds did not reach cycc.exe as CYRIUS_BOUNDS=1: $(sed -n 3p "$W/stub.log")"
fi
if run 'bounds = false\n' build; then
    grep -qx 'bounds=0' "$W/stub.log" || fail "axis 6: [build] bounds = false did not reach cycc.exe as CYRIUS_BOUNDS=0: $(sed -n 3p "$W/stub.log")"
fi
[ "$FAIL" = "$x" ] && echo "  ok axis 6: --bounds reaches cycc.exe as CYRIUS_BOUNDS=1, [build] bounds = false as CYRIUS_BOUNDS=0"
# axis 7 (6.7.8): every compiler flag the POSIX arm injects crosses the PE arm — several at once.
# 6.7.12 (D5): `--pie` is refused by the Windows CLI before anything compiles (axis 7b), so the
# set is --strict-pin + --bounds; CYRIUS_PIE stays unset.
x=$FAIL
if run '' build --strict-pin --bounds; then
    for v in strict_pin bounds; do
        grep -qx "$v=1" "$W/stub.log" || fail "axis 7: cyrius build --strict-pin --bounds: $v did not reach cycc.exe as 1: $(grep "^$v=" "$W/stub.log")"
    done
    grep -qx 'pie=unset' "$W/stub.log" || fail "axis 7: CYRIUS_PIE reached cycc.exe from a build without --pie"
    grep -qx 'poison=unset' "$W/stub.log" || fail "axis 7: CYRIUS_POISON reached cycc.exe from a build without --poison"
fi
if run '' fuzz --poison fuzz/h.fcyr; then
    grep -qx 'poison=1' "$W/stub.log" || fail "axis 7: cyrius fuzz --poison did not reach cycc.exe as CYRIUS_POISON=1: $(grep '^poison=' "$W/stub.log")"
fi
[ "$FAIL" = "$x" ] && echo "  ok axis 7: --strict-pin and --bounds reach cycc.exe together (CYRIUS_STRICT_PIN=1, CYRIUS_BOUNDS=1), fuzz --poison as CYRIUS_POISON=1"
x=$FAIL
printf '[package]\nname = "p"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p.exe"\n' > "$W/p/cyrius.cyml"
rm -f "$W/stub.log"
p7rc=0; ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_STRICT -u CYRIUS_BOUNDS -u CYRIUS_STRICT_PIN -u CYRIUS_PIE -u CYRIUS_POISON CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 wine "$W/home/bin/cyrius.exe" build --strict-pin --pie --bounds ) > "$W/out" 2>&1 || p7rc=$?
[ "$p7rc" -eq 1 ] || fail "axis 7b: cyrius.exe build --strict-pin --pie --bounds exited $p7rc, not 1"
grep -qF 'error: --pie is not available from the Windows CLI: cycc.exe emits PE only' "$W/out" || fail "axis 7b: --pie was not refused by name: $(head -3 "$W/out" | tr '\n' ' ')"
[ -f "$W/stub.log" ] && fail "axis 7b: the compiler ran for a refused --pie"
[ "$FAIL" = "$x" ] && echo "  ok axis 7b: --pie is refused by name on cyrius.exe (rc 1) before the compiler runs (6.7.12, D5)"
# axis 8 (6.7.21): `cyrius build --target=cx` hands cycc_cx.exe the same flags (compile()'s PE arm: the
# `_cc_flag_inject` entries set on the process, `--strict` on the command line through
# `_win_compile_spawn_err`). It spawned cycc_cx.exe through `_win_compile_spawn` with neither, so
# `--target=cx --strict --strict-pin --bounds` reached it as a plain build. The stub stands in for
# cycc_cx.exe beside cyrius.exe; a plain --target=cx build is the control (no flag reaches it).
x=$FAIL
cp "$W/home/bin/cycc.exe" "$W/home/bin/cycc_cx.exe"
if run '' build --target=cx --strict --strict-pin --bounds src/main.cyr build/p.cyx; then
    has_flag --strict || fail "axis 8: cyrius build --target=cx --strict did not put --strict on cycc_cx.exe's command line: $(head -1 "$W/stub.log")"
    for v in strict_pin bounds; do
        grep -qx "$v=1" "$W/stub.log" || fail "axis 8: cyrius build --target=cx --strict-pin --bounds: $v did not reach cycc_cx.exe as 1: $(grep "^$v=" "$W/stub.log")"
    done
    head -1 "$W/stub.log" | grep -qi 'cycc_cx' || fail "axis 8: the stub that ran was not cycc_cx.exe: $(head -1 "$W/stub.log")"
fi
if run '' build --target=cx src/main.cyr build/p.cyx; then
    has_flag --strict && fail "axis 8: --strict reached cycc_cx.exe from a plain --target=cx build"
    grep -qx "dce=$DEF" "$W/stub.log" || fail "axis 8: the default CYRIUS_DCE=$DEF did not reach cycc_cx.exe: $(grep '^dce=' "$W/stub.log")"
    for v in strict_pin bounds pie poison; do
        grep -qx "$v=unset" "$W/stub.log" || fail "axis 8: $v reached cycc_cx.exe from a plain --target=cx build: $(grep "^$v=" "$W/stub.log")"
    done
fi
rm -f "$W/home/bin/cycc_cx.exe"
[ "$FAIL" = "$x" ] && echo "  ok axis 8: cyrius build --target=cx hands cycc_cx.exe --strict (command line), CYRIUS_STRICT_PIN=1 and CYRIUS_BOUNDS=1 (environment); a plain --target=cx build CYRIUS_DCE=$DEF and none of those"
x=$FAIL
if run '' lint src/main.cyr; then
    has_flag --allow-undef || fail "axis 3: lint's pre-pass did not hand cycc.exe --allow-undef: $(head -1 "$W/stub.log")"
    has_flag --syntax-only || fail "axis 3: lint's pre-pass did not hand cycc.exe --syntax-only: $(head -1 "$W/stub.log")"
fi
[ "$FAIL" = "$x" ] && echo "  ok axis 3: lint's syntax pre-pass hands cycc.exe --allow-undef and --syntax-only"
x=$FAIL
printf '[package]\nname = "p"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p.exe"\n\n[lib]\nmodules = ["src/lib.cyr"]\n' > "$W/p/cyrius.cyml"
rm -f "$W/stub.log"
d4rc=0; ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_STRICT CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 wine "$W/home/bin/cyrius.exe" distlib ) > "$W/out" 2>&1 || d4rc=$?
[ "$d4rc" -ne 0 ] || fail "axis 4: cyrius.exe distlib exited 0 — the sidecar cannot be verified on this host"
grep -q 'NOT written' "$W/out" || fail "axis 4: cyrius.exe distlib did not refuse by name: $(head -3 "$W/out" | tr '\n' ' ')"
[ -f "$W/p/dist/p.deps" ] && fail "axis 4: cyrius.exe distlib wrote an unverified sidecar"
[ "$FAIL" = "$x" ] && echo "  ok axis 4: cyrius.exe distlib refuses by name (rc $d4rc) and writes no unverified sidecar"

x=$FAIL
printf '[package]\nname = "p"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p.exe"\ndefines = ["A"]\n' > "$W/p/cyrius.cyml"
LONG=$(i=0; while [ $i -lt 60 ]; do [ $i -gt 0 ] && printf ','; printf 'D%03d_xxxxxx' $i; i=$((i + 1)); done)
[ "${#LONG}" -gt 512 ] || fail "axis 5 fixture: CYRIUS_DEFINES is ${#LONG} bytes (must be past 512)"
pc() {   # pc <CYRIUS_DEFINES value>: cyrius.exe build --print-config, its build.defines line in $W/pc
    ( cd "$W/p" && env -u CYRIUS_DCE CYRIUS_DEFINES="$1" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 wine "$W/home/bin/cyrius.exe" build --print-config ) > "$W/out" 2>&1 || true
    grep 'build.defines' "$W/out" | tr -d '\r' > "$W/pc"
}
pc Z
grep -qF '["Z"]  (environment: CYRIUS_DEFINES)' "$W/pc" || fail "axis 5 control: a short CYRIUS_DEFINES did not reach cyrius.exe's --print-config: $(head -c 200 "$W/pc"; head -2 "$W/out" | tr '\n' ' ')"
pc "$LONG"
grep -qF '"D059_xxxxxx"]  (environment: CYRIUS_DEFINES)' "$W/pc" \
    || fail "axis 5: a ${#LONG}-byte CYRIUS_DEFINES was not read on cyrius.exe (the manifest's value won): $(head -c 200 "$W/pc")"
[ "$FAIL" = "$x" ] && echo "  ok axis 5: a ${#LONG}-byte CYRIUS_DEFINES beats [build] defines on cyrius.exe (a short one is the control)"

# axis 9 (6.7.22): a -D value is checked on cyrius.exe as on POSIX
x=$FAIL
if run '' build -D AA=3; then
    grep -qF "warn: -D: 'AA=3' defines a name spelled that way, not AA; to give AA a value, write a space for the '=': 'AA 3'" "$W/out" \
        || fail "axis 9: cyrius.exe build -D AA=3 was not warned: $(head -3 "$W/out" | tr '\n' ' ')"
fi
rm -f "$W/stub.log"
d9rc=0; ( cd "$W/p" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 wine "$W/home/bin/cyrius.exe" build -D 'AA,BB' ) > "$W/out" 2>&1 || d9rc=$?
[ "$d9rc" -eq 1 ] && grep -qF "error: a define is not a name: -D: 'AA,BB'" "$W/out" || fail "axis 9: cyrius.exe build -D AA,BB was not refused by name (rc $d9rc): $(head -3 "$W/out" | tr '\n' ' ')"
[ -f "$W/stub.log" ] && fail "axis 9: the compiler ran for a refused -D"
[ "$FAIL" = "$x" ] && echo "  ok axis 9: cyrius.exe warns -D AA=3 and refuses -D AA,BB by name before the compiler runs"

# axis 10 (6.8.2): a build that fails leaves the program that was there, and no temp; one that works replaces it. cycc.exe
# wrote to the output itself, and a failure deleted it.
x=$FAIL
mkdir -p "$W/p/build"
for sel in "" --target=cx; do
    [ -z "$sel" ] || cp "$W/home/bin/cycc.exe" "$W/home/bin/cycc_cx.exe"
    printf old > "$W/p/build/p.exe"
    if STUB_FAILS=1 run '' build $sel src/main.cyr build/p.exe; then
        [ "$(cat "$W/p/build/p.exe" 2> /dev/null)" = old ] || fail "axis 10: build $sel: a failed compile did not leave the old build/p.exe: '$(cat "$W/p/build/p.exe" 2>&1 | head -c 60)'"
    fi
    if run '' build $sel src/main.cyr build/p.exe; then
        [ "$(cat "$W/p/build/p.exe" 2> /dev/null)" = new ] || fail "axis 10: build $sel: a compile that worked did not replace build/p.exe: $(head -3 "$W/out" | tr '\n' ' ')"
    fi
    rm -f "$W/p/build/p.exe"; mkdir "$W/p/build/p.exe"
    if run '' build $sel src/main.cyr build/p.exe; then
        grep -q "error: .*could not rename the temp output onto: build/p.exe" "$W/out" || fail "axis 10: build $sel: an output that is a directory is not named: $(head -3 "$W/out" | tr '\n' ' ')"
    fi
    rmdir "$W/p/build/p.exe"
    left=$(ls "$W/p/build" | grep '\.tmp\.' || true)
    [ -z "$left" ] || fail "axis 10: build $sel left $left behind"
done
rm -f "$W/home/bin/cycc_cx.exe"
[ "$FAIL" = "$x" ] && echo "  ok axis 10: a failed build leaves the old program and no temp, for cycc.exe and cycc_cx.exe; an output it cannot replace is named"

# axis 11 (6.8.6): what the CLI sets for the compiler is put back before the program runs. Windows has no envp to hand a
# child, so the arm sets this process's own environment, which the program inherits next; on POSIX it never saw any of it.
x=$FAIL
mkdir -p "$W/real/bin"; cp "$W/home/bin/cyrius.exe" "$W/real/bin/"; ln -s "$ROOT/lib" "$W/real/lib"
"$W/cc_win" < src/main_win.cyr > "$W/real/bin/cycc.exe" 2> /dev/null && [ -s "$W/real/bin/cycc.exe" ] || fail "axis 11: src/main_win.cyr does not build for PE"
ln -s "$ROOT/lib" "$W/p/lib"
cat > "$W/p/src/env.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
fn say(name): i64 {
    var v = getenv(name);
    if (v == 0) { v = "unset"; }
    elif (load8(v) == 0) { v = "empty"; }
    sys_write(1, v, strlen(v));
    sys_write(1, " ", 1);
    return 0;
}
fn main(): i64 {
    alloc_init();
    sys_write(1, "env: ", 5);
    say("CYRIUS_BOUNDS");
    say("CYRIUS_DCE");
    say("CYRIUS_STRICT_PIN");
    say("CYRIUS_POISON");
    sys_write(1, ".\n", 2);
    return 0;
}
var r = main();
syscall(60, r);
CYR
cp "$W/p/src/env.cyr" "$W/p/fuzz/env.fcyr"; cp "$W/p/src/env.cyr" "$W/p/src/env.tcyr"
prog_env() {   # prog_env <row> <want: bounds dce strict_pin poison> <NAME=value or -> <verb> [args...]: what the program of that command reads
    row=$1; want=$2; set_=$3; shift 3
    [ "$set_" = - ] && set_=A=1
    printf '[package]\nname = "p"\n\n[build]\ndce = true\n' > "$W/p/cyrius.cyml"   # so each of them sets CYRIUS_DCE=1 for cycc.exe
    ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_BOUNDS -u CYRIUS_STRICT_PIN -u CYRIUS_POISON "$set_" CYRIUS_HOME="$W/real" CYRIUS_RESOLVED=1 timeout 300 wine "$W/real/bin/cyrius.exe" "$@" ) > "$W/out" 2>&1 || true
    got=$(tr -d '\r' < "$W/out" | sed -n 's/.*env: \(.*\) \..*/\1/p')
    [ "$got" = "$want" ] || fail "axis 11: $row: the program reads CYRIUS_BOUNDS, _DCE, _STRICT_PIN, _POISON = '$got', want '$want': $(head -4 "$W/out" | tr '\r\n' '  ')"
}
prog_env "a plain run" "unset unset unset unset" - run src/env.cyr
prog_env "run --bounds" "unset unset unset unset" - run --bounds src/env.cyr
prog_env "run --bounds, CYRIUS_BOUNDS=0 in the shell" "0 unset unset unset" CYRIUS_BOUNDS=0 run --bounds src/env.cyr
prog_env "run --bounds, CYRIUS_BOUNDS set and empty" "empty unset unset unset" CYRIUS_BOUNDS= run --bounds src/env.cyr
prog_env "run, CYRIUS_DCE=0 in the shell" "unset 0 unset unset" CYRIUS_DCE=0 run src/env.cyr
prog_env "test --bounds" "unset unset unset unset" - test --bounds src/env.tcyr
prog_env "fuzz --poison" "unset unset unset unset" - fuzz --poison fuzz/env.fcyr
rm -f "$W/p/lib" "$W/p/src/env.cyr" "$W/p/src/env.tcyr" "$W/p/fuzz/env.fcyr"
[ "$FAIL" = "$x" ] && echo "  ok axis 11: the program that run, test and fuzz start sees the shell's CYRIUS_BOUNDS, _DCE, _STRICT_PIN and _POISON, not what the compiler was given"

# axis 12 (6.8.6): `capacity` has a command line of its own, which hands cycc.exe CYRIUS_DCE=0: with the flag the meter
# read the compiler's tables after the dead code had gone.
x=$FAIL
printf '[package]\nname = "p"\n\n[build]\ndce = true\n' > "$W/p/cyrius.cyml"
rm -f "$W/stub.log"
( cd "$W/p" && CYRIUS_DCE=1 CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 wine "$W/home/bin/cyrius.exe" capacity src/main.cyr ) > "$W/out" 2>&1 || true
grep -qx 'dce=0' "$W/stub.log" 2> /dev/null || fail "axis 12: cyrius capacity with CYRIUS_DCE=1 set handed cycc.exe '$(grep '^dce=' "$W/stub.log" 2> /dev/null || echo nothing)', want dce=0: $(head -2 "$W/out" | tr '\n' ' ')"
[ "$FAIL" = "$x" ] && echo "  ok axis 12: cyrius capacity hands cycc.exe CYRIUS_DCE=0, whatever the shell and the manifest say"

# axis 13 (6.8.6): the project's FAE key and name reach cycc.exe from a shell that names agnos
x=$FAIL
"$CC" < tests/fixtures/fae/fae_ref.cyr > "$W/ref" 2> /dev/null && chmod +x "$W/ref" || fail "axis 13: fae_ref.cyr does not build"
printf '[package]\nname = "p13"\nversion = "1.3"\n\n[build]\nfae = true\n' > "$W/p/cyrius.cyml"
made() {   # made <row> <want> <NAME=value or -> <args of build...>: what the image is, and a FAE file's name, version and files
    row=$1; want=$2; set_=$3; shift 3
    [ "$set_" = - ] && set_=A=1
    rm -f "$W/p/f.out"
    ( cd "$W/p" && env -u CYRIUS_FAE -u CYRIUS_TARGET_WIN -u CYRIUS_TARGET_AGNOS -u CYRIUS_TARGET_EFI -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM "$set_" CYRIUS_HOME="$W/real" CYRIUS_RESOLVED=1 timeout 300 wine "$W/real/bin/cyrius.exe" build "$@" ) > "$W/out" 2>&1 || true
    case $(od -An -tx1 -N4 "$W/p/f.out" 2> /dev/null | tr -d ' ') in
        46414500) got="fae $(dd if="$W/p/f.out" bs=1 skip=160 count=48 2> /dev/null | tr '\0' ' ' | awk '{ print $1, $2 }') $("$W/ref" dust "$W/p/f.out" | awk '!s[$5]++ { print $5 }' | tr '\n' ' ' | sed 's/ $//')" ;;
        4d5a*) got=pe ;; 7f454c46) got=elf ;; *) got=none ;;
    esac
    [ "$got" = "$want" ] || fail "$row: got '$got', want '$want': $(head -3 "$W/out" | tr '\r\n' '  ')"
}
made "axis 13: the key, a shell that names agnos" "fae p13 1.3 src/main.cyr" CYRIUS_TARGET_AGNOS=1 'src\main.cyr' f.out
mkdir -p "$W/p/src/sub/deep"
printf 'include "bz.cyr"\ninclude "deep/dz.cyr"\nfn main(): i64 { return bz() + dz(); }\nvar r = main();\n' > "$W/p/src/sub/e.cyr"
printf 'fn bz(): i64 { var a = 1; return a; }\n' > "$W/p/src/sub/bz.cyr"
printf 'fn dz(): i64 { var a = 2; return a; }\n' > "$W/p/src/sub/deep/dz.cyr"
wantp="fae p13 1.3 src/sub/e.cyr src/sub/bz.cyr src/sub/deep/dz.cyr"
made "axis 13: an entry in a folder" "$wantp" CYRIUS_TARGET_AGNOS=1 src/sub/e.cyr f.out
cp "$W/p/f.out" "$W/f.fae" 2> /dev/null || true
for e in 'src\sub\e.cyr' '.\src\sub\e.cyr'; do
    made "axis 13: the entry with $e" "$wantp" CYRIUS_TARGET_AGNOS=1 "$e" f.out
    cmp -s "$W/p/f.out" "$W/f.fae" || fail "axis 13: the entry with $e: not the file that src/sub/e.cyr gives"
done
# A whole path: nothing beside the entry is found then (`_source_incdir`), so the entry is a file with no include.
made "axis 13: a file with no include" "fae p13 1.3 src/main.cyr" CYRIUS_TARGET_AGNOS=1 src/main.cyr f.out
cp "$W/p/f.out" "$W/f.fae" 2> /dev/null || true
full=$(winepath -w "$W/p/src/main.cyr" 2> /dev/null)
low=$(printf '%s' "$full" | cut -c1 | tr 'A-Z' 'a-z')$(printf '%s' "$full" | cut -c2-)
[ "$full" != "$low" ] || fail "axis 13: winepath gave no capital drive letter: '$full'"
for e in "$full" "$low"; do
    made "axis 13: the whole path $e" "fae p13 1.3 src/main.cyr" CYRIUS_TARGET_AGNOS=1 "$e" f.out
    cmp -s "$W/p/f.out" "$W/f.fae" || fail "axis 13: the whole path $e: not the file that src/main.cyr gives"
done
# A drive of its own for the project: its root ends in the separator (`P:\`).
ln -s "$W/p" "$WP/dosdevices/p:"
made "axis 13: the drive's own root" "fae p13 1.3 src/main.cyr" CYRIUS_TARGET_AGNOS=1 'p:\src\main.cyr' f.out
rm -f "$WP/dosdevices/p:"
made "axis 13: the key, a build for Windows" pe - src/main.cyr f.out
made "axis 13: --no-fae, CYRIUS_FAE=1 in the shell" pe CYRIUS_FAE=1 --no-fae src/main.cyr f.out
[ "$FAIL" = "$x" ] && echo "  ok axis 13: [build] fae and the project's name reach cycc.exe when the shell names agnos; a build for Windows is a PE with the key and with --no-fae over CYRIUS_FAE=1"

# axis 14 (6.8.6): the argument --win beats a format of the shell, as on every other system
x=$FAIL
printf '[package]\nname = "p14"\n' > "$W/p/cyrius.cyml"
made "axis 14: control: CYRIUS_TARGET_AGNOS=1 alone" elf CYRIUS_TARGET_AGNOS=1 src/main.cyr f.out
made "axis 14: control: no --win" pe - src/main.cyr f.out
cp "$W/p/f.out" "$W/f.pe" 2> /dev/null || true
for v in CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_EFI=1 CYRIUS_MACHO=1 CYRIUS_MACHO_ARM=1 CYRIUS_FAE=1 -; do
    made "axis 14: --win, $v in the shell" pe $v --win src/main.cyr f.out
    cmp -s "$W/p/f.out" "$W/f.pe" || fail "axis 14: --win, $v in the shell: not the program that a plain build gives"
done
cap() {   # cap <NAME=value>: the figures of `capacity --win` with it in the shell
    ( cd "$W/p" && env -u CYRIUS_FAE -u CYRIUS_TARGET_WIN -u CYRIUS_TARGET_AGNOS -u CYRIUS_TARGET_EFI -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM "$1" CYRIUS_HOME="$W/real" CYRIUS_RESOLVED=1 timeout 300 wine "$W/real/bin/cyrius.exe" capacity --win src/main.cyr ) 2>&1 | tr -d '\r' || true
}
capw=$(cap A=1)
case $capw in *code_size*) ;; *) fail "axis 14: capacity --win gives no figures: $(printf '%s' "$capw" | head -3 | tr '\n' ' ')" ;; esac
for v in CYRIUS_TARGET_WIN=0 CYRIUS_TARGET_AGNOS=1 CYRIUS_TARGET_EFI=1 CYRIUS_MACHO=1 CYRIUS_FAE=1; do
    got=$(cap $v)
    [ "$got" = "$capw" ] || fail "axis 14: capacity --win, $v in the shell: $(printf '%s' "$got" | grep -m1 code_size), want $(printf '%s' "$capw" | grep -m1 code_size)"
done
[ "$FAIL" = "$x" ] && echo "  ok axis 14: --win beats each format that the shell names: a PE for Windows, and its figures from capacity"

[ "$FAIL" = 0 ] || exit 1
echo "PASS: build_config_windows_arm (dce, bounds, --strict-pin, --poison, --strict, --allow-undef, --syntax-only reach the compiler on the PE arm — cycc.exe, and cycc_cx.exe for --target=cx; --pie is refused by name; an environment rung past 512 bytes is read; the program run next sees the shell's environment; under wine)"
