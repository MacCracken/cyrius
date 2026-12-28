#!/bin/sh
# include_fallback_every_host.sh — the installed library is found from outside a project on Windows and macOS too.
#
# WHY. `include "lib/string.cyr"` in a directory with no lib/ is read from the store slot of the compiler's own version,
# <home>/versions/<VERSION>/lib/ (src/frontend/lex/readfile.cyr). Through 6.8.4 only the Linux compilers did that, so
# on macOS and Windows the README's first program, `cyrius run hello.cyr` in an empty directory, stopped with `cannot
# open include file: lib/string.cyr` although the install held the file.
#
# include_fallback_cyrius_home.sh is the Linux gate and the model of the rows: the two homes' slots define DIFFERENT
# fns, so the wrong home fails the compile with the undefined-fn refusal and no home with `cannot open include file`.
#
# ROWS
#   W   (wine, a prefix of its own) cycc.exe and cycc_cx.exe, both built from this tree. The home is CYRIUS_HOME, else
#       USERPROFILE\.cyrius, the CLI's rule on Windows (cbt/core.cyr find_tools): CYRIUS_HOME first; empty is unset; a
#       set one whose slot lacks the file, or that names nothing, is an error and never USERPROFILE's copy; `\` and `/`;
#       a relative one; a user name with a space and with letters outside ASCII; 1984 bytes of UTF-8 accepted, 1985 and
#       2100 no fallback at all; a too long USERPROFILE no fallback, and no harm to CYRIUS_HOME; HOME is not asked.
#       With neither variable there is NO fallback: nothing is read from the root of the current drive, where another
#       user can make a directory (rows `planted`, from C:\, where \root\.cyrius, \.cyrius and \versions are laid out).
#       The pin-drift check is said once, whichever home was chosen and with none; CYRIUS_STRICT_PIN refuses.
#   C   (wine) the CLI: the README's program, run in an empty directory; a project's include of a module its [deps]
#       stdlib does not list is compiled and named in one hint, --locked too; the switch that asks the compiler for it
#       is not in the environment of the program run next, and a value the user gave it is still there, an empty one
#       too; a pin that is not installed names install.ps1, for `cyriusly install` is refused on Windows
#   M   both macOS compilers call the scan and the selection (neither is in their CYRIUS_DCE_VERBOSE dead list) and
#       hold the slot's path. They run on a Mac only: rows H
#   A   agnos has no home and no slots: its cycc and cycc_cx hold no slot path
#   H   every hardware leg of scripts/cross-os-selfhost.sh runs the README's program outside a project, against the
#       leg's own home, and so does the check that installs a release (funcgate-posix.sh, cass-install-gate.ps1)
#
# MUTATION (programs/dev/mutate.cyr runs these):
# mutant: windows_none src/frontend/lex/readfile.cyr _env_scan_homes "    _env_scan_home_w(st, 1, \"CYRIUS_HOME\");\n    _env_scan_home_w(st, 2, \"USERPROFILE\");\n    return 0;" => "    return 0 - 1;" -> "W [cycc.exe] userprofile"
# mutant: home_on_windows src/frontend/lex/readfile.cyr _env_scan_homes "\"USERPROFILE\"" => "\"HOME\"" -> "W [cycc.exe] userprofile"
# mutant: falls_through src/frontend/lex/readfile.cyr _cl_select "if (chl == 0 - 2) { return 0; }" => "if (chl == 0 - 2) { chl = 0; }" -> "W [cycc.exe] chome_1985"
# mutant: cut_short src/backend/common/env.cyr _env_w2u8 "if (o + k > cap) { return 0 - 1; }" => "if (o + k > cap) { break; }" -> "W [cycc.exe] chome_1985, not its first"
# mutant: ascii_only src/backend/common/env.cyr _env_w2u8 "if (cp >= 0x80) { k = 2; }\n        if (cp >= 0x800) { k = 3; }" => "" -> "W [cycc.exe] user_name"
# mutant: root_default src/frontend/lex/readfile.cyr _cl_select "if (load64(st + 40) <= 0) { return 0; }\n        if (_cl_append(load64(st + 56)) != 0) { return 0; }" => "if (load64(st + 40) <= 0) { if (_cl_append(\"/root\") != 0) { return 0; } }\n        else { if (_cl_append(load64(st + 56)) != 0) { return 0; } }" -> "W [cycc.exe] planted"
# mutant: drift_twice src/frontend/lex/readfile.cyr _init_cyrius_lib "    if (_env_scan_homes(&st) == 0) {" => "    _check_cyml_pin_drift();\n    if (_env_scan_homes(&st) == 0) {" -> "W [cycc.exe] drift"
# mutant: drift_needs_home src/frontend/lex/readfile.cyr _init_cyrius_lib "        #ifndef CYRIUS_TARGET_LINUX\n        _check_cyml_pin_drift();\n        #endif\n" => "" -> "W [cycc.exe] drift_no_home"
# mutant: macos_none src/frontend/lex/readfile.cyr _env_scan_homes "    var envp = _env_entry_vec();\n    if (envp == 0) { return 0 - 1; }\n    return _env_scan_homes_vec(st, envp);" => "    return 0 - 1;" -> "M main_x86_macho"
# mutant: agnos_too src/frontend/lex/readfile.cyr _init_cyrius_lib "    #ifndef CYRIUS_TARGET_AGNOS\n" => "    #ifndef CYRIUS_TARGET_NONE\n" -> "A "
# mutant: no_hint cbt/build.cyr compile "var w_note = _cc_win_note_on(w_own);" => "var w_note = 0;" -> "C a project"
# mutant: switch_left cbt/build.cyr _cc_win_note_off "return _win_setenv(\"CYRIUS_NOTE_STORE_INCLUDES\", was);" => "return was;" -> "C the program run next"
# mutant: users_value_lost cbt/build.cyr _cc_win_note_on "return was;" => "return 0;" -> "C the user's own value"
# mutant: users_empty_lost cbt/build.cyr _cc_win_note_on "getenv(\"CYRIUS_NOTE_STORE_INCLUDES\")" => "_win_getenv_alloc(\"CYRIUS_NOTE_STORE_INCLUDES\")" -> "C ... and one that is set and empty"
# mutant: posix_advice cbt/core.cyr _install_advice "run install.ps1 (cyriusly install is not available on Windows) with the archive of release " => "run: cyriusly install " -> "C a pin that is not installed"
# mutant: leg_dropped scripts/cross-os-selfhost.sh - "\n    _co_outside ach " => "\n    : _co_outside ach " -> "H the ach leg"
# mutant: built_at_home cbt/commands/audit.cyr - "&& cd $D && CYRIUS_HOME=$D/ih $D/ih/bin/cyrius build $D/tx.cyr" => "&& CYRIUS_HOME=$D/ih $D/ih/bin/cyrius build $D/tx.cyr" -> "H ... from the directory"
# CHANGELOG [6.8.5]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
G=include_fallback_every_host
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
VER=$(sed -n 's/^var _VERSION_TOOLCHAIN *= *"\(.*\)";.*/\1/p' src/version_str.cyr)
[ -n "$VER" ] || { echo "FAIL: $G: could not read _VERSION_TOOLCHAIN from src/version_str.cyr"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wine"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0
skips=0
# CYRIUS_RESOLVED: a CLI that ran a pinned version hands it to its children (`cyrius audit --internal` runs check.sh), and
# with it the pin of row C is not looked at
unset CYRIUS_RESOLVED CYRIUS_LOCKED CYRIUS_LOCAL
unset CYRIUS_HOME CYRIUS_STRICT_PIN CYRIUS_NO_WARN_PIN_DRIFT CYRIUS_NOTE_STORE_INCLUDES CYRIUS_LIB_OVERLAY CYRIUS_BOUNDS \
    CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_TARGET_WIN CYRIUS_MACHO CYRIUS_MACHO_ARM 2> /dev/null || true
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: got '$2', want '$3'"; fi; }

# ── M: the two macOS compilers; A: agnos ────────────────────────────────────────────────────────
mkdir "$T/cc"
hold() { if grep -aqF "$2" "$1"; then echo yes; else echo no; fi; }
n=0
for d in $(drivers target=macho-x86_64) $(drivers target=macho-aarch64); do
    n=$((n + 1))
    CYRIUS_DCE_VERBOSE=1 drv_image "$d" "$T/cc" "$T/$d.img" || { bad "M $d: $DRV_WHY"; continue; }
    grep -q '^  dead: ' "$T/$d.img.err" || { bad "M $d: the build named no dead fn, so the row below says nothing"; continue; }
    dead=$(grep -cE '^  dead: (_env_scan_homes|_env_scan_homes_vec|_env_entry_vec|_cl_select|_cl_append)$' "$T/$d.img.err" || true)
    # a fn only a dead one calls is not listed: the scan of the entry stack is the one a build without it lacks
    is "M $d scans its entry stack for the home and selects the slot" "$dead $(hold "$T/$d.img" /.cyrius) $(hold "$T/$d.img" /versions/)" "0 yes yes"
done
is "M both macOS compilers were read" "$n" 2
for d in main main_cx; do
    CYRIUS_TARGET_AGNOS=1 "$CC" < "src/$d.cyr" > "$T/$d.agnos" 2> "$T/agnos.err" && [ -s "$T/$d.agnos" ] \
        || { bad "A $d does not build for agnos: $(grep -a -m1 '^error' "$T/agnos.err")"; continue; }
    is "A $d for agnos has the drift check and no store slot" "$(hold "$T/$d.agnos" 'cyrius.cyml pins ') $(hold "$T/$d.agnos" /versions/)" "yes no"
done

# ── H: the hardware legs and the install checks (read; they run there) ──────────────────────────
CO=scripts/cross-os-selfhost.sh
for h in ecb ach pi rv; do
    is "H the $h leg runs the README's program outside a project" "$(grep -c "^    _co_outside $h " $CO)" 1
done
is "H the cass leg does too" "$(grep -c '^    _co_outside_cass ' $CO)" 1
is "H funcgate-posix.sh runs it after an install" "$(grep -c '^r=0; "\$CY" run hello.cyr ' scripts/funcgate-posix.sh)" 1
is "H the audit's two Mac installs build a program that includes lib/string.cyr" "$(grep -c "printf 'include .\"lib/string.cyr.\".*; ssh .* \(ecb\|ach\) " cbt/commands/audit.cyr)" 2
is "H ... from the directory they made, which has no lib/ and no manifest" "$(grep -cF 'sh $D/install.sh >/dev/null 2>&1 && cd $D && CYRIUS_HOME=$D/ih $D/ih/bin/cyrius build $D/' cbt/commands/audit.cyr)" 2
is "H cass-install-gate.ps1 runs it after an install" "$(grep -c 'cyrius.exe") run hello.cyr$' scripts/cass-install-gate.ps1)" 1

# ── W: the Windows compilers, under wine ────────────────────────────────────────────────────────
if ! command -v wine > /dev/null 2>&1; then
    echo "  SKIP: W and C: wine is not installed; the cass leg runs the README's program on Windows"
    skips=$((skips + 1))
else
    { drv_cc main_win "$T/cc" && drv_image main_win "$T/cc" "$T/cycc.exe"; } || { echo "FAIL: $G: the PE compiler does not build: $DRV_WHY"; exit 1; }
    "$T/cc/main_win" < src/main_cx.cyr > "$T/cycc_cx.exe" 2> "$T/cx.err" && [ -s "$T/cycc_cx.exe" ] \
        || { echo "FAIL: $G: src/main_cx.cyr does not build for Windows: $(grep -a -m1 '^error' "$T/cx.err")"; exit 1; }
    "$T/cc/main_win" < cbt/cyrius.cyr > "$T/cyrius.exe" 2> "$T/cli.err" && [ -s "$T/cyrius.exe" ] \
        || { echo "FAIL: $G: cbt/cyrius.cyr does not build for Windows: $(grep -a -m1 '^error' "$T/cli.err")"; exit 1; }
    # LC_ALL: wine reads this environment in the locale's character set, and the default one has no ä
    export WINEPREFIX="$WP" HOME="$T/whome" XDG_CACHE_HOME="$T/whome/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' LC_ALL=C.UTF-8
    mkdir -p "$T/whome"
    wine cmd /c exit 0 > /dev/null 2>&1 || true   # create the prefix before a row that is timed
    # A holds .cyrius (a USERPROFILE), B is a CYRIUS_HOME, C one whose slot lacks the file
    A="$T/A"; B="$T/B"; C="$T/C"; U="$T/Ann Ж ä"
    slot() { mkdir -p "$1/versions/$VER/lib" && echo "fn $2(): i64 { return $3; }" > "$1/versions/$VER/lib/zz_w.cyr"; }
    slot "$A/.cyrius" zz_from_up 11 && slot "$B" zz_from_ch 22 && slot "$C" zz_other 0 && slot "$U/.cyrius" zz_from_up 11 \
        || { echo "FAIL: $G: cannot lay out the homes"; exit 1; }
    mv "$C/versions/$VER/lib/zz_w.cyr" "$C/versions/$VER/lib/zz_other.cyr"
    CD="$WP/drive_c/zz"; mkdir -p "$T/cwd" "$T/pin" "$CD"
    for d in "$T/cwd" "$T/pin" "$CD"; do
        printf 'include "lib/zz_w.cyr"\nsyscall(60, zz_from_ch());\n' > "$d/mc.cyr"
        printf 'include "lib/zz_w.cyr"\nsyscall(60, zz_from_up());\n' > "$d/mu.cyr"
    done
    printf '[package]\nname = "zzpin"\nversion = "0.1.0"\ncyrius = "0.0.1"\n' > "$T/pin/cyrius.cyml"
    for r in root/.cyrius .cyrius .; do slot "$WP/drive_c/$r" zz_from_up 11; done
    # wine gives every program its own USERPROFILE, so a .bat sets the row's: %ZZ_UP%, unset when that is
    printf '@echo off\r\ncd /d "%%ZZ_D%%"\r\nset USERPROFILE=%%ZZ_UP%%\r\n"%%ZZ_CC%%" < %%ZZ_M%%.cyr > "%%ZZ_O%%.out" 2> "%%ZZ_O%%.err"\r\n(echo %%errorlevel%%)> "%%ZZ_O%%.rc"\r\n' > "$T/r.bat"
    # w <main> <dir> <USERPROFILE or -> <CYRIUS_HOME or -> [NAME=VALUE...] -> $RC, $T/r.out, $T/r.err
    w() {
        _m=$1; _d=$2; _u=$3; _h=$4; shift 4
        rm -f "$T"/r.out "$T"/r.err "$T"/r.rc
        [ "$_u" = - ] || set -- "$@" "ZZ_UP=$_u"
        [ "$_h" = - ] || set -- "$@" "CYRIUS_HOME=$_h"
        env "$@" "ZZ_CC=Z:$CX" "ZZ_M=$_m" "ZZ_D=$_d" "ZZ_O=Z:$T/r" timeout 300 wine cmd /c "Z:$T/r.bat" > /dev/null 2>&1 || true
        RC=$(tr -d '\r ' < "$T/r.rc" 2> /dev/null || echo none)
    }
    # row <ok|nofile|undef> <main> <name> <USERPROFILE> <CYRIUS_HOME> [dir]
    row() {
        w "$2" "${6:-Z:$T/cwd}" "$4" "$5"
        _fn=zz_from_ch; [ "$2" = mc ] || _fn=zz_from_up
        got="rc $RC: $(grep -a -v '^note' "$T/r.err" 2> /dev/null | head -1 | tr -d '\r' || true)"
        case $1 in
            ok) { [ "$RC" = 0 ] && [ -s "$T/r.out" ]; } && got=ok ;;
            nofile) { [ "$RC" = 1 ] && grep -q 'cannot open include file: lib/zz_w.cyr' "$T/r.err"; } && got=nofile ;;
            undef) { [ "$RC" = 1 ] && grep -qE "undefined function '$_fn'|^ *- $_fn" "$T/r.err"; } && got=undef ;;
        esac
        is "W [$L] $3" "$got" "$1"
    }
    # drift <count> <name> <main> <USERPROFILE> <CYRIUS_HOME>
    drift() { w "$3" "Z:$T/pin" "$4" "$5"; is "W [$L] $2" "$(grep -c 'cyrius.cyml pins 0.0.1' "$T/r.err" || true)" "$1"; }
    # longpath <base> <n>: base padded with `/.` steps to n bytes, so that it and every prefix of the padding name base
    longpath() {
        _p=$1
        while [ "${#_p}" -lt "$(($2 - 1))" ]; do _p="$_p/."; done
        [ "${#_p}" -ge "$2" ] || _p="$_p/"
        printf '%s' "$_p"
    }
    ZA="Z:$A"; ZB="Z:$B"
    ZBS=$(printf '%s' "$ZB" | tr / '\\')
    B1984=$(longpath "$ZB" 1984); B1985=$(longpath "$ZB" 1985); B2100=$(longpath "$ZB" 2100); A2100=$(longpath "$ZA" 2100)
    for L in cycc.exe cycc_cx.exe; do
        CX="$T/$L"
        row ok mu userprofile "$ZA" -
        row undef mc "userprofile, the other fn" "$ZA" -
        row ok mc chome_first "$ZA" "$ZB"
        row undef mu "chome_first, the other fn" "$ZA" "$ZB"
        row ok mc chome_alone - "$ZB"
        row ok mc chome_backslashes - "$ZBS"
        row ok mu empty_chome "$ZA" ""
        row nofile mu slot_lacks_the_file "$ZA" "Z:$C"
        row nofile mu chome_names_nothing "$ZA" "Z:$T/none"
        row ok mc chome_relative "$ZA" "../B"
        row ok mu user_name "Z:$U" -
        row ok mu "user_name, as CYRIUS_HOME" - "Z:$U/.cyrius"
        row ok mc chome_1984 "$ZA" "$B1984"
        row nofile mu chome_1985 "$ZA" "$B1985"
        row nofile mc "chome_1985, not its first 1984 bytes" "$ZA" "$B1985"
        row nofile mc chome_2100 "$ZA" "$B2100"
        row nofile mu userprofile_2100 "$A2100" -
        row ok mc "userprofile_2100 does not stop CYRIUS_HOME" "$A2100" "$ZB"
        row nofile mu "planted: neither variable" - - 'C:\zz'
        row nofile mu "planted: an empty CYRIUS_HOME and no USERPROFILE" - "" 'C:\zz'
        row ok mu "planted, the control: the directory named" - 'C:\root\.cyrius' 'C:\zz'
        drift 1 "drift, by CYRIUS_HOME" mc - "$ZB"
        drift 1 "drift, by USERPROFILE" mu "$ZA" -
        drift 1 drift_no_home mu - -
        w mc "Z:$T/pin" - "$ZB" CYRIUS_STRICT_PIN=1
        is "W [$L] strict" "$RC $(grep -c '(CYRIUS_STRICT_PIN)' "$T/r.err" || true)" "1 1"
    done
    CX="$T/cycc.exe"
    w mc "Z:$T/cwd" - "$ZB"
    cp "$T/r.out" "$T/ran.exe" 2> /dev/null || true
    x=0; timeout 300 wine "$T/ran.exe" > /dev/null 2>&1 || x=$?
    is "W the program built from CYRIUS_HOME's slot runs" "$x" 22
    # HOME: wine keeps this box's from its programs, so the .bat gives one
    printf '@echo off\r\nset HOME=%%ZZ_H%%\r\n"%s"\r\n' "Z:$T/r.bat" > "$T/h.bat"
    rm -f "$T"/r.rc "$T"/r.err
    env ZZ_H="$ZA" "ZZ_CC=Z:$CX" ZZ_M=mu "ZZ_D=Z:$T/cwd" "ZZ_O=Z:$T/r" timeout 300 wine cmd /c "Z:$T/h.bat" > /dev/null 2>&1 || true
    is "W HOME is not asked" "$(tr -d '\r ' < "$T/r.rc" 2> /dev/null || echo none) $(grep -c 'cannot open include file' "$T/r.err" || true)" "1 1"
    w mc "Z:$T/cwd" - "$ZB" CYRIUS_NOTE_STORE_INCLUDES=1
    is "W the note names the file" "$(grep -a '^note: "' "$T/r.err" | tr -d '\r')" "note: \"lib/zz_w.cyr\" read from the toolchain store ($ZB/versions/$VER/lib/zz_w.cyr), included by \"<source>\""

    # ── C: the CLI ──────────────────────────────────────────────────────────────────────────────
    H="$T/install/.cyrius"; mkdir -p "$H/bin" "$H/versions/$VER/bin" "$T/empty"
    cp -R lib "$H/versions/$VER/lib"
    for f in cycc.exe cyrius.exe; do cp "$T/$f" "$H/bin/$f"; cp "$T/$f" "$H/versions/$VER/bin/$f"; done
    printf '@echo off\r\ncd /d "%%ZZ_D%%"\r\nset USERPROFILE=%%ZZ_UP%%\r\n"%%ZZ_UP%%\\.cyrius\\bin\\cyrius.exe" %%ZZ_A%% > "%%ZZ_O%%.out" 2> "%%ZZ_O%%.err"\r\n(echo %%errorlevel%%)> "%%ZZ_O%%.rc"\r\n' > "$T/c.bat"
    # cli <dir> <arguments> [NAME=VALUE...] -> $RC, $T/c.out, $T/c.err (no CRs)
    cli() {
        _d=$1; _a=$2; shift 2
        rm -f "$T"/c.out "$T"/c.err "$T"/c.rc
        env "$@" "ZZ_UP=Z:$T/install" "ZZ_D=Z:$_d" "ZZ_A=$_a" "ZZ_O=Z:$T/c" timeout 300 wine cmd /c "Z:$T/c.bat" > /dev/null 2>&1 || true
        RC=$(tr -d '\r ' < "$T/c.rc" 2> /dev/null || echo none)
        for _f in out err; do tr -d '\r' < "$T/c.$_f" > "$T/c.u" 2> /dev/null; mv "$T/c.u" "$T/c.$_f"; done
    }
    printf 'include "lib/string.cyr"\n\nfn main() {\n    println("Hello from Cyrius");\n    return 0;\n}\n' > "$T/empty/hello.cyr"
    cli "$T/empty" "run hello.cyr"
    is "C the README's program in a directory of its own" "$RC $(cat "$T/c.out") $(ls "$T/empty")" "0 Hello from Cyrius hello.cyr"
    printf 'fn zz_five(): i64 { return 5; }\n' > "$H/versions/$VER/lib/zz_five.cyr"   # in the slot alone
    P="$T/proj"; mkdir -p "$P/src"
    printf '[package]\nname = "zz"\nversion = "0.1.0"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/zz.exe"\n\n[deps]\nstdlib = ["syscalls", "string", "io"]\n' "$VER" > "$P/cyrius.cyml"
    # 5: the switch is unset, 6: it is 0, 8: it is set and empty, 7: anything else
    cat > "$P/src/main.cyr" <<'CYR'
include "lib/zz_five.cyr"
fn main() {
    var e = getenv("CYRIUS_NOTE_STORE_INCLUDES");
    if (e == 0) { return zz_five(); }
    if (load8(e) == 0) { return 8; }
    return if (streq(e, "0") == 1) { 6 } else { 7 };
}
CYR
    HINT='hint: include "lib/zz_five.cyr" compiled the toolchain'"'"'s copy — lib/ and cyrius.lock do not cover it; add "zz_five" to [deps] stdlib in cyrius.cyml'
    cli "$P" deps
    is "C the project's cyrius deps" "$RC" 0
    cli "$P" build
    is "C a project's include of a module it does not list: compiled, one hint" "$RC $(grep '^hint: include' "$T/c.err") $(grep -c '^note: "' "$T/c.err" || true)" "0 $HINT 0"
    cli "$P" "build --locked"
    is "C ... and under --locked" "$RC $(grep '^hint: include' "$T/c.err")" "0 $HINT"
    cli "$P" "run src/main.cyr"
    is "C the program run next does not inherit the switch" "$RC $(grep -c '^hint: include' "$T/c.err" || true)" "5 1"
    cli "$P" "run src/main.cyr" CYRIUS_NOTE_STORE_INCLUDES=0
    is "C the user's own value of it is still there" "$RC $(grep -c '^hint: include' "$T/c.err" || true)" "6 1"
    cli "$P" "run src/main.cyr" CYRIUS_NOTE_STORE_INCLUDES=
    is "C ... and one that is set and empty" "$RC $(grep -c '^hint: include' "$T/c.err" || true)" "8 1"
    cli "$T/pin" "build mu.cyr o.exe"
    is "C a pin that is not installed names install.ps1" \
        "$RC $(grep -cxF '  run install.ps1 (cyriusly install is not available on Windows) with the archive of release 0.0.1' "$T/c.err" || true) $(grep -c 'run: cyri' "$T/c.err" || true)" "1 1 0"
    _wine_down "$WP"
fi

echo "$G: $GATE_ROWS passed, $GATE_FAILS failed"
[ "$GATE_FAILS" -eq 0 ] || exit 1
[ "$skips" -eq 0 ] || { echo "SKIP: $G: the rows named above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; }
exit 0
