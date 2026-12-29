#!/bin/sh
# tests/gates/toolchain/driver_list_once.sh — the compiler drivers are listed once: tests/gates/drivers.inc.
#
# WHY. 43 gates ran over src/main*.cyr or a part of it, and each carried the names by hand, in eight spellings
# (`main_win`, `src/main_win.cyr`, `pe:src/main_win.cyr`, `"main_cx cc_cx"`, `for f in aarch64 win cx` over
# `src/main_$f.cyr`, a list variable, an `ls`, a build a line). A new driver was in none of them, and each stayed
# green. Four lists had already lost one: self_compile_no_large_static_advisory.sh and strict_pin_every_host.sh the
# native aarch64 compiler, the check driver's CVE-05 scan and version-bump.sh the Intel macOS one. The gates take
# their list from the shared table now, and one that sources it with a driver missing from it fails by name.
#
# ROWS
#   P   the table and the tree, on a scratch tree: the same set is silent; a planted src/main_zz.cyr, a row
#       whose driver is gone, and a manifest that names no cycc each end the gate that sources the file, naming it
#   F   the table's facts, measured for every driver: F1 the backend it includes, F2 the image it writes, F3 the
#       image it is itself, F4 what it writes runs here and exits 42 (a SKIP by name without the emulator), F5 the
#       program that drv_run starts has the arguments and the stdin it was given, whatever runs it
#   H   the helpers: a selector that means nothing gives a word no driver has, never an empty loop; drv_seen
#       names what is missing; a PE is not run without the gate's own WINEPREFIX; a missing emulator is 77 / a
#       skip by name; H7 drv_notyet takes what a made-up target has not got yet, and no other error beside it;
#       H8 drv_wrote tells an image from that, and leaves the warnings beside it to be read; H9 a NOT YET row says
#       the reason drv_notyet allowed for it, and no other after it; once cyrius.cyml names that target's compiler nothing
#       waits for it, and nothing does for any backend of the tree: each ships
#   L   no gate lists drivers by hand: L1 the reader on a fixture per spelling, and on what is no list; L2 the
#       gates, the check driver and scripts/. A list is two or more drivers in a `for`, in a value or in `set --`,
#       three in one command or in a here-document, or four of the table's labels in a gate that sources it. A gate
#       that names four drivers at all lists them, and says so with `drv_seen` (then a new one fails it). Three
#       hand-written legs are no list: what they check is the shared front end's (`drivers sample=yes`).
#       A driver written as its stem (`aarch64 win cx`) counts like its name in a file that spells `main_$x`
#       anywhere, whatever carries the stem there: the loop's variable, a function's $1, a list variable, `set --`.
#       `# driver-names: <reason, three words or more>` on the line, or the line before it, excuses it.
#   W   a gate that can run a PE through the helper exports a WINEPREFIX of its own and stops its server on EXIT
#       (gates_never_write_tree.sh axis 9 reads a gate's own text, and `wine` is not in it)
#   D   the document that shows the source tree, docs/architecture/cyrius.md, names every driver (D1), every backend
#       (D2) and every file of a backend (D3). README.md links to it and shows no tree (6.8.5)
#   S   a compiler that runs under an emulator is not there on every box, and drv_cc / drv_emit say so by 77: a gate
#       that builds one in a loop over the table keeps that code and tells it from a failure. S1 the reader on a
#       fixture of each kind; S2 the gates
#
# mutant: row_gone tests/gates/drivers.inc - "main_cx              cx    cx       linux-x86_64    cyx            direct        cxvm          main          -                   yes\n" => "" -> "src/main_cx.cyr is a driver with no row in the table"
# mutant: planted_driver_unseen tests/gates/drivers.inc - "if ! drv \"$_drv_d\" driver > /dev/null 2>&1; then" => "if false; then" -> "P2 "
# mutant: planted_list tests/gates/diagnostics/dx_multi_error.sh - "for _fk in $(drivers); do" => "for _fk in main main_win main_aarch64 main_aarch64_native main_x86_macho main_aarch64_macho main_cx; do" -> "L2 tests/gates/diagnostics/dx_multi_error.sh:"
# mutant: planted_stems tests/gates/frontend/struct_duplicate_field.sh - "for d in $(drivers here=direct); do\n" => "for f in aarch64 win cx; do cat \"src/main_$f.cyr\"; done > /dev/null\nfor d in $(drivers here=direct); do\n" -> "L2 tests/gates/frontend/struct_duplicate_field.sh:"
# mutant: planted_stem_value tests/gates/frontend/struct_duplicate_field.sh - "for d in $(drivers here=direct); do\n" => "FORKS=\"aarch64 win cx\"; mk() { cat \"src/main_$1.cyr\"; }; for f in $FORKS; do mk $f; done > /dev/null\nfor d in $(drivers here=direct); do\n" -> "L2 tests/gates/frontend/struct_duplicate_field.sh:"
# mutant: planted_builds tests/gates/diagnostics/nested_fn_refused.sh - "OTHERS=\"\" " => "cat src/main_win.cyr > /dev/null\ncat src/main_cx.cyr > /dev/null\ncat src/main_aarch64.cyr > /dev/null\ncat src/main_x86_macho.cyr > /dev/null\nOTHERS=\"\" " -> "L2 tests/gates/diagnostics/nested_fn_refused.sh:"
# mutant: wrong_backend tests/gates/drivers.inc - "x86m  x86      macos-x86_64" => "x86m  aarch64  macos-x86_64" -> "F1 main_x86_macho"
# mutant: wrong_target tests/gates/drivers.inc - "windows-x86_64  pe-x86_64 " => "windows-x86_64  elf-x86_64" -> "F2 main_win"
# mutant: wrong_host tests/gates/drivers.inc - "linux-aarch64   elf-aarch64" => "linux-x86_64    elf-aarch64" -> "F3 main_aarch64_native"
# mutant: wrong_runner tests/gates/drivers.inc - "cyx            direct        cxvm " => "cyx            direct        direct" -> "F4 main_cx"
# mutant: cx_args_lost tests/gates/drivers.inc drv_run "\"$_drv_dir/cxvm\" \"$_drv_p\" \"$@\" ;;" => "\"$_drv_dir/cxvm\" \"$@\" < \"$_drv_p\" ;;" -> "F5 main_cx"
# mutant: empty_loop tests/gates/drivers.inc - "echo \"drivers-inc:no-driver-has:$(echo \"$*\" | tr ' ' ,)\"; return 1" => "return 1" -> "H1 "
# mutant: shared_prefix tests/gates/drivers.inc _drv_wine "[ -n \"\\${WINEPREFIX:-}\" ] ||" => "true ||" -> "H4 "
# mutant: emulator_assumed tests/gates/drivers.inc drv_cc "DRV_WHY=\"$_drv_h is not installed\"; return 77" => ":" -> "H5 "
# mutant: own_error_hidden tests/gates/drivers.inc _drv_lacks "= \"$_drv_n\" ]; then\n            DRV_WHY" => "!= 0 ]; then\n            DRV_WHY" -> "H7 "
# mutant: peer_assumed_missing tests/gates/drivers.inc _drv_lacks "if [ -f \"$ROOT/$_drv_a\" ]; then return 1; fi" => "" -> "H7 "
# mutant: shipped_still_waits tests/gates/drivers.inc drv_notyet "if _drv_ships \"$_drv_b\"; then" => "if false; then" -> "H9 "
# mutant: shipped_by_one_name_only tests/gates/drivers.inc _drv_ships "for _drv_s in $(drivers \"backend=$1\"); do" => "for _drv_s in $_drv_d; do" -> "H9 "
# mutant: manifest_not_read tests/gates/drivers.inc - "if ! _drv_manifest; then" => "if false; then" -> "P4 "
# mutant: a_reason_of_its_own tests/gates/drivers.inc drv_notyet_row "if [ -z \"$_DRV_WAITS\" ] || [ \"$DRV_WHY\" != \"$_DRV_WAITS\" ]; then" => "if false; then" -> "H9 "
# mutant: allowed_once_for_all tests/gates/drivers.inc drv_notyet_row "    _DRV_WAITS=\"\" " => "    : " -> "H9 "
# mutant: any_reason_after_one tests/gates/drivers.inc drv_notyet_row " || [ \"$DRV_WHY\" != \"$_DRV_WAITS\" ]" => "" -> "H9 "
# mutant: nothing_written_passes tests/gates/drivers.inc drv_wrote "if [ \"$2\" = 0 ]; then [ -s \"$3\" ]; return; fi" => "if [ \"$2\" = 0 ]; then return 0; fi" -> "H8 "
# mutant: warnings_lost tests/gates/drivers.inc drv_wrote "$0 !~ lib' \"$4\"" => "0' \"$4\"" -> "H8 "
# mutant: no_teardown tests/gates/codegen/simd_iv_ops_every_target.sh - "trap '_wine_down \"$WP\"; rm -rf \"$T\"' EXIT" => "trap 'rm -rf \"$T\"' EXIT" -> "W tests/gates/codegen/simd_iv_ops_every_target.sh"
# mutant: driver_not_documented docs/architecture/cyrius.md - "`src/main_riscv64.cyr`" => "the riscv64 one" -> "D1 docs/architecture/cyrius.md"
# mutant: backend_file_not_documented docs/architecture/cyrius.md - "`jump`, `fixup`, `syscalls` (the system call routing)" => "`fixup`, `syscalls` (the system call routing)" -> "D3 docs/architecture/cyrius.md"
# mutant: missing_emulator_is_red tests/gates/codegen/frame_before_parameters.sh - "    rc=0; drv_emit \"$d\" \"$T\" || rc=$?\n" => "    drv_emit \"$d\" \"$T\" || { bad \"build: $l: $DRV_WHY\"; continue; }\n    rc=0\n" -> "S2 tests/gates/codegen/frame_before_parameters.sh:"
# CHANGELOG [6.8.1]
set -u
G=driver_list_once
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
SKIPS=0

# ── P: the table and the tree ───────────────────────────────────────────────────────────────────
P="$T/p"; mkdir -p "$P/src"; cp cyrius.cyml "$P/"
for d in $(drivers); do : > "$P/src/$d.cyr"; done
sourced() { rc=0; ROOT="$P" sh -c '. "$1"; echo sourced' x "$ROOT/tests/gates/drivers.inc" > "$T/p.out" 2>&1 || rc=$?; }
sourced
if [ "$rc" = 0 ] && [ "$(cat "$T/p.out")" = sourced ]; then ok "P1 the table's drivers are the tree's: silent"
else bad "P1 the same set: rc $rc, $(head -1 "$T/p.out")"; fi
: > "$P/src/main_zz.cyr"
sourced
if [ "$rc" = 1 ] && [ "$(cat "$T/p.out")" = "FAIL: tests/gates/drivers.inc: src/main_zz.cyr is a driver with no row in the table: no gate covers it" ]; then
    ok "P2 a planted src/main_zz.cyr ends the gate, by name"
else bad "P2 a planted src/main_zz.cyr: rc $rc, $(head -1 "$T/p.out")"; fi
rm "$P/src/main_zz.cyr" "$P/src/main_win.cyr"
sourced
if [ "$rc" = 1 ] && [ "$(cat "$T/p.out")" = "FAIL: tests/gates/drivers.inc: the table's row 'main_win' has no src/main_win.cyr" ]; then
    ok "P3 a row whose driver is gone ends the gate, by name"
else bad "P3 a row whose driver is gone: rc $rc, $(head -1 "$T/p.out")"; fi
: > "$P/src/main_win.cyr"
p4=""
for m in 's/"cycc", //' '/^bins = /d' 's/^\[release\]$/[made-up]/'; do
    sed "$m" cyrius.cyml > "$P/cyrius.cyml"
    sourced
    [ "$rc" = 1 ] && [ "$(cat "$T/p.out")" = "FAIL: tests/gates/drivers.inc: cyrius.cyml's [release] lists do not name cycc: which compilers ship is not known" ] || p4="$p4 $m: rc $rc, $(head -1 "$T/p.out");"
done
if [ -z "$p4" ]; then ok "P4 a manifest whose [release] lists name no cycc ends the gate, by name"; else bad "P4 a manifest without cycc:$p4"; fi

# ── F: the facts, measured ──────────────────────────────────────────────────────────────────────
hex() { od -An -tx1 -j"$2" -N"$3" "$1" | tr -d ' \n'; }
# fmt <image> -> the word its header is, as the target column spells it
fmt() {
    case $(hex "$1" 0 4) in
        7f454c46) case $(hex "$1" 18 2) in 3e00) echo elf-x86_64 ;; b700) echo elf-aarch64 ;; f300) echo elf-riscv64 ;; *) echo "elf-machine-$(hex "$1" 18 2)" ;; esac ;;
        4d5a*) case $(hex "$1" "$(($(od -An -tu4 -j60 -N4 "$1") + 4))" 2) in 6486) echo pe-x86_64 ;; *) echo pe ;; esac ;;
        cffaedfe) case $(hex "$1" 4 4) in 07000001) echo macho-x86_64 ;; 0c000001) echo macho-aarch64 ;; *) echo macho ;; esac ;;
        435958*) echo cyx ;;
        *) echo "unknown:$(hex "$1" 0 4)" ;;
    esac
}
export WINEPREFIX="$T/wp"
mkdir "$T/cc"
printf 'var x = 42;\nsyscall(60, x);\n' > "$T/v.cyr"
cat > "$T/a.cyr" <<'CYR'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/args.cyr"
args_init();
var i = 1;
while (argv(i) != 0) { sys_write(1, argv(i), strlen(argv(i))); sys_write(1, ";", 1); i = i + 1; }
var b[64];
var n = sys_read(0, &b, 64);
if (n > 0) { sys_write(1, &b, n); }
sys_exit(argc() + 40);
CYR
n=0
for d in $(drivers); do
    n=$((n + 1))
    be=$(sed -n 's|^include "src/backend/\([a-z0-9_]*\)/.*|\1|p' "src/$d.cyr" | grep -vxE 'common|js|macho|pe|fae' | sort -u | tr '\n' ' ')
    if [ "$be" = "$(drv "$d" backend) " ]; then ok "F1 $d includes src/backend/$(drv "$d" backend)/"
    else bad "F1 $d: the table says $(drv "$d" backend), its source includes: $be"; fi
    if ! drv_emit "$d" "$T/cc" || ! "$T/cc/$d.emit" < "$T/v.cyr" > "$T/$d.v" 2> "$T/$d.err"; then
        if [ "$(drv "$d" here)" = direct ] || command -v "$(drv "$d" here)" > /dev/null 2>&1; then bad "F2 $d: no program from it: $DRV_WHY"
        else echo "  SKIP: F2 / F4 $d: $DRV_WHY"; SKIPS=$((SKIPS + 1)); fi
    else
        got=$(fmt "$T/$d.v")
        if [ "$got" = "$(drv "$d" target)" ]; then ok "F2 $d writes $got"; else bad "F2 $d: the table says $(drv "$d" target), it writes $got"; fi
        if drv_runs "$d"; then
            rc=0; drv_run "$d" "$T/cc" "$T/$d.v" < /dev/null > "$T/$d.run" 2>&1 || rc=$?
            if [ "$rc" = 42 ]; then ok "F4 $d: its program runs here ($(drv "$d" runs)), exit 42"
            else bad "F4 $d: its program ($(drv "$d" runs)) exits $rc, want 42: $(head -1 "$T/$d.run")"; fi
            rc=0; "$T/cc/$d.emit" < "$T/a.cyr" > "$T/$d.a" 2> "$T/$d.err" || rc=$?
            if [ "$rc" = 0 ]; then printf typed | drv_run "$d" "$T/cc" "$T/$d.a" one "two words" > "$T/$d.run" 2>&1 || rc=$?; fi
            if [ "$rc $(cat "$T/$d.run")" = "43 one;two words;typed" ]; then ok "F5 $d: two arguments and a stdin arrive"
            else bad "F5 $d: with two arguments and a stdin its program exits $rc: $(head -1 "$T/$d.run")"; fi
        elif [ "$(drv "$d" runs)" != none ]; then echo "  SKIP: F4 $d: $DRV_WHY"; SKIPS=$((SKIPS + 1)); fi
    fi
    case $(drv "$d" host) in linux-*) want=elf ;; windows-*) want=pe ;; macos-*) want=macho ;; *) want="no-format-for" ;; esac
    want="$want-$(drv "$d" host | sed 's/^[a-z]*-//')"
    if ! drv_image "$d" "$T/cc" "$T/$d.img"; then bad "F3 $d: $DRV_WHY"
    elif [ "$(fmt "$T/$d.img")" = "$want" ]; then ok "F3 $d itself is $want, for $(drv "$d" host)"
    else bad "F3 $d: the table's host is $(drv "$d" host), its image $(fmt "$T/$d.img")"; fi
done
[ "$n" -ge 8 ] || bad "F: only $n drivers (floor 8)"

# ── H: the helpers ──────────────────────────────────────────────────────────────────────────────
h1=""
for s in colour=red here here=mars; do rc=0; o=$(drivers "$s") || rc=$?; h1="$h1$rc:$o "; done
if [ "$h1" = "1:drivers-inc:no-such-fact:colour 1:drivers-inc:bad-selector:here 1:drivers-inc:no-driver-has:here=mars " ]; then
    ok "H1 a selector that means nothing gives one word no driver has"
else bad "H1 the three bad selectors gave: $h1"; fi
nt=$(for d in $(drivers); do drv "$d" target; done | sort -u | wc -l | tr -d ' ')
o=$(drv_distinct target); got=$(for d in $o; do drv "$d" target; done | sort | uniq -c | awk '$1 == 1' | wc -l | tr -d ' ')
rc=0; bw=$(drv_distinct colour 2> /dev/null) || rc=$?
if [ "$got" = "$nt" ] && [ "$rc:$bw" = 1:drivers-inc:no-such-fact:colour ]; then ok "H2 drv_distinct target: one driver for each of the $nt targets"
else bad "H2 drv_distinct target gave $(echo "$o" | tr '\n' ' ')for $nt targets; a bad fact: $rc:$bw"; fi
rc=0; o=$(drv_seen gate $(drivers)) || rc=$?
r2=0; o2=$(drv_seen gate $(drivers driver!=main_cx driver!=main_aarch64)) || r2=$?
if [ "$rc:$o" = 0: ] && [ "$r2" = 1 ] && case $o2 in *"no leg covers src/main_aarch64.cyr src/main_cx.cyr ("*) true ;; *) false ;; esac; then
    ok "H3 drv_seen is silent on all of them and names the two left out"
else bad "H3 drv_seen: all: rc $rc '$o'; two left out: rc $r2 '$o2'"; fi
mkdir "$T/bin"; printf '#!/bin/sh\necho "wine ran"\n' > "$T/bin/wine"; chmod +x "$T/bin/wine"   # a stand-in: none is started
for d in $(drivers runs=wine); do
    rc=0; ( unset WINEPREFIX; PATH="$T/bin:$PATH"; drv_run "$d" "$T/cc" "$T/$d.v" ) > "$T/h4" 2>&1 || rc=$?
    if [ "$rc" = 1 ] && grep -q 'exports no WINEPREFIX of its own' "$T/h4"; then ok "H4 $d: a PE is not run without the gate's own WINEPREFIX"
    else bad "H4 $d: a PE run without a WINEPREFIX: rc $rc, $(head -1 "$T/h4")"; fi
done
mkdir "$T/none"
no_emulator() {   # what <command> says on a box with no emulator installed
    ( command() { return 1; }; rc=0; "$@" || rc=$?; echo "$rc $DRV_WHY" )
}
for d in $(drivers here!=direct here!=none); do
    o=$(no_emulator drv_cc "$d" "$T/none")
    if [ "$o" = "77 $(drv "$d" here) is not installed" ]; then ok "H5 $d without its emulator: 77, by name"
    else bad "H5 $d without its emulator: $o"; fi
done
no_emulator drv_legs "$T/none" > "$T/h6"
want=$(drivers here=direct | wc -l | tr -d ' '); got=$(wc -l < "$T/none/legs" | tr -d ' ')
left=$( { drivers here!=direct here!=none; drivers here=direct runs!=direct runs!=cxvm; } | grep -c '^main' || true)
if [ "$got" = "$want" ] && [ "$(grep -c 'is not installed$' "$T/none/legs.skip" || true)" = "$left" ]; then ok "H6 drv_legs without an emulator: $got legs, the $left others in legs.skip by name"
else bad "H6 drv_legs without an emulator: $got legs (want $want), skipped: $(tr '\n' ';' < "$T/none/legs.skip")"; fi
# H7: what a target does not have yet is told from a failure by what the compiler said, never by the driver's name. Every
# backend of the tree ships, so the target is made up: a row more in the table, and a root whose cyrius.cyml leaves its
# compiler out (H9 puts it in).
Z="$T/zz"; mkdir -p "$Z/lib"
keep=$ROOT; table=$_DRV_TABLE
_DRV_TABLE="${table}main_zz zz zz linux-x86_64 elf-zz direct qemu-zz main - -
"
cp cyrius.cyml "$Z/"; ROOT=$Z; _drv_manifest || bad "H7 the made-up root's manifest is not read"
notyet() {   # <driver> <stderr text> -> what drv_notyet makes of it, and what it printed
    printf "$2" > "$T/h7"
    if drv_notyet "$1" "$T/h7" > "$T/h7.out"; then echo "$DRV_WHY$(cat "$T/h7.out")"; else echo "no$(cat "$T/h7.out")"; fi
}
uw_of() { echo "error:a.cyr:1:2: the $1 backend cannot compile this yet: EFNPRO is not written\n    fn f() {\n"; }
uw=$(uw_of zz); own="error:a.cyr:3:1: undefined variable 'zz'\n"; peer="error:lib/a.cyr:1:1: undefined variable 'X'\n"
np="lib/ has no system calls for it: no lib/syscalls_zz_linux.cyr"
h7=""
[ "$(notyet main_zz "warning: w\n$uw$uw")" = "the zz backend has not written 2 emitter(s) it needs, EFNPRO first" ] || h7="$h7 unwritten"
[ "$(notyet zz "$uw")" = "the zz backend has not written 1 emitter(s) it needs, EFNPRO first" ] || h7="$h7 by-label"
[ "$(notyet main_zz "$uw$own")" = no ] || h7="$h7 own-error"
[ "$(notyet main_zz "")" = no ] || h7="$h7 silent"
for d in $(drivers "backend!=zz"); do [ "$(notyet "$d" "$uw")" = no ] || h7="$h7 $d:another-backend"; done
[ "$(notyet main_zz "$peer")" = "$np" ] || h7="$h7 no-peer"
[ "$(notyet main_zz "$peer$own")" = no ] || h7="$h7 no-peer-own-error"
: > "$Z/lib/syscalls_zz_linux.cyr"
[ "$(notyet main_zz "$peer")" = no ] || h7="$h7 has-peer"
if [ -z "$h7" ]; then ok "H7 drv_notyet: an unwritten emitter and a missing system-call peer, each alone; any other error is a failure"
else bad "H7 drv_notyet:$h7"; fi
# H8: a compile's result, for a gate that goes on with it: an image, or a named NOT YET row and what else was said
wrote() {   # <rc> <image text> <stderr text> -> <return> <DRV_IMAGE> <NOT YET rows> <the stderr that is left, | for a newline>
    printf "$2" > "$T/h8.img"; printf "$3" > "$T/h8.err"; r=0
    drv_wrote main_zz "$1" "$T/h8.img" "$T/h8.err" "a row" > "$T/h8.out" || r=$?
    echo "$r $DRV_IMAGE $(grep -c '^  NOT YET: a row: ' "$T/h8.out" || true) $(tr '\n' '|' < "$T/h8.err")"
}
h8=""
[ "$(wrote 0 image "warning: w\n")" = "0 1 0 warning: w|" ] || h8="$h8 image"
[ "$(wrote 0 "" "")" = "1 1 0 " ] || h8="$h8 rc-0-and-nothing-written"
[ "$(wrote 1 "" "warning: w\n$uw    ^\nnote: n\n")" = "0 0 1 warning: w|note: n|" ] || h8="$h8 not-yet"
[ "$(wrote 1 "" "$uw$own")" = "1 0 0 $(printf "$uw$own" | tr '\n' '|')" ] || h8="$h8 own-error"
if [ -z "$h8" ]; then ok "H8 drv_wrote: an image, a NOT YET row with the rest of what was said kept, or a failure"
else bad "H8 drv_wrote:$h8"; fi
# H9: a compiler that ships lacks nothing, and a row's reason is the one drv_notyet allowed for it. The rows first, while the
# made-up one is still not in the manifest: a row that was allowed lets no other through
h9=""
ended="FAIL: drivers.inc: a NOT YET row that drv_notyet did not allow: a row:"
allowed="  NOT YET: row 1: the zz backend has not written 1 emitter(s) it needs, EFNPRO first"
printf "$uw" > "$T/h9.uw"; printf "$own" > "$T/h9.own"; printf "$(uw_of riscv64)" > "$T/h9.rv"
o=$( DRV_WHY="a reason of its own"; drv_notyet_row "a row"; echo "went on" ) || true
[ "$o" = "$ended a reason of its own" ] || h9="$h9 a-row-nothing-allowed"
o=$( drv_notyet main_zz "$T/h9.uw"; drv_notyet_row "row 1"; drv_notyet main_zz "$T/h9.own" || true
     DRV_WHY="a reason of its own"; drv_notyet_row "a row"; echo "went on" ) || true
[ "$o" = "$allowed
$ended a reason of its own" ] || h9="$h9 its-own-reason-after-an-allowed-row"
o=$( drv_notyet main_zz "$T/h9.uw"; drv_notyet main_zz "$T/h9.uw"; drv_notyet_row "row 1"; drv_notyet_row "a row"; echo "went on" ) || true
[ "$o" = "$allowed
$ended ${allowed#*row 1: }" ] || h9="$h9 one-row-for-two-compiles-then-a-second"
o=$( drv_notyet main_zz "$T/h9.uw"; drv_notyet main_riscv64 "$T/h9.rv" > /dev/null || true; drv_notyet_row "a row"; echo "went on" ) || true
[ "$o" = "$ended the riscv64 backend has not written 1 emitter(s) it needs, EFNPRO first" ] || h9="$h9 a-shipped-driver-after-an-allowed-compile"
# the made-up one is in the manifest now
sed 's/^\(cross_bins = .*\)\]$/\1, "cycc_zz"]/' cyrius.cyml > "$Z/cyrius.cyml"; _drv_manifest || bad "H9 the made-up root's manifest is not read"
rm "$Z/lib/syscalls_zz_linux.cyr"
ships() { echo "no  FAIL: $2; cyrius.cyml ships the $1 compiler, so nothing waits for it"; }
[ "$(notyet main_zz "$uw")" = "$(ships zz "the zz backend has not written 1 emitter(s) it needs, EFNPRO first")" ] || h9="$h9 unwritten"
[ "$(notyet main_zz "$peer")" = "$(ships zz "$np")" ] || h9="$h9 no-peer"
[ "$(notyet main_zz "$uw$own")" = no ] || h9="$h9 own-error"
[ "$(wrote 1 "" "warning: w\n$uw")" = "1 0 0 $(printf "warning: w\n$uw" | tr '\n' '|')" ] || h9="$h9 drv_wrote"
ROOT=$keep; _DRV_TABLE=$table; _drv_manifest || bad "H9 cyrius.cyml is not read"
nd=0
for d in $(drivers); do   # each spelling of a driver: a native or a Mac's own compiler ships as its backend does
    nd=$((nd + 1)); b=$(drv "$d" backend)
    [ "$(notyet "$d" "$(uw_of "$b")")" = "$(ships "$b" "the $b backend has not written 1 emitter(s) it needs, EFNPRO first")" ] || h9="$h9 $d"
done
if [ -z "$h9" ]; then ok "H9 nothing waits for a compiler cyrius.cyml ships: the made-up one, and the tree's $nd drivers"
else bad "H9 a shipped compiler:$h9"; fi

# ── L: no gate lists the drivers by hand ────────────────────────────────────────────────────────
cat > "$T/lists.awk" <<'AWK'
# every literal driver list in the files named, one line each; with lists=1 a file may name any number by hand
function names(s,   w, pre, cnt, had) {   # how many drivers s names: src/main_x.cyr, main_x.cyr, main_x, main.cyr
    cnt = 0; split("", had)
    while (match(s, /main[A-Za-z0-9_]*(\.cyr)?/)) {
        w = substr(s, RSTART, RLENGTH); pre = RSTART > 1 ? substr(s, RSTART - 1, 1) : " "
        s = substr(s, RSTART + RLENGTH)
        if (pre ~ /[A-Za-z0-9_$.-]/ || w == "main") continue
        sub(/\.cyr$/, "", w)
        if (w in isdrv && !(w in had)) { had[w] = 1; cnt++; if (w != "main") all[w] = 1 }
    }
    return cnt
}
function words(s, set, pfx,   n, a, i, c, had) {   # how many of the set's names are words of s
    c = 0; split("", had); n = split(s, a, /[ \t"':|;(){}]+/)
    for (i = 1; i <= n; i++) if (((pfx a[i]) in set) && !(a[i] in had)) { had[a[i]] = 1; c++; if (pfx != "") allst[pfx a[i]] = 1 }
    return c
}
function out(k, l, n) {   # one report a line
    if (n in excused || (n - 1) in excused || n in said) return
    said[n] = 1
    gsub(/[ \t]+/, " ", l); printf "%s:%d: %s: %s\n", fname, n, k, substr(l, 1, 120)
}
# one place that may hold a list: by name when s names `min` drivers, else by stem, held back until the whole file is
# read (a function or a variable may carry the stem to `main_$x`), else, where `lab`, by four of the table's labels
function place(k, s, n, min, lab) {
    if (names(s) >= min) { out(k, s, n); return 1 }
    if (words(s, isdrv, "main_") >= min) { ns++; sk[ns] = k; sl[ns] = s; sn[ns] = n }
    if (lab && table && words(s, islab, "") >= 4) { out(k ", by label", s, n); return 1 }
    return 0
}
function assigns(s) {   # s is `X="..`, `export X="..` or `set -- ..`, and takes its words from no command
    sub(/^[ \t({]*((then|do|else)[ \t]+)?((export|readonly|local)[ \t]+)?/, "", s)
    return s ~ /^([A-Za-z_][A-Za-z0-9_]*=["']|set[ \t]+--)/ && s !~ /=["']?\$\(/
}
function endfile(   n, w) {
    if (stem) for (n = 1; n <= ns; n++) out(sk[n] ", by stem", sl[n], sn[n])
    if (stem) for (w in allst) all[w] = 1
    n = 0; for (w in all) n++
    if (n >= 4 && !seen && !filex && !lists) printf "%s:1: file: names %d drivers by hand, and no drv_seen says which it covers\n", fname, n
}
BEGIN {
    n = split(drivers, a, " "); for (i = 1; i <= n; i++) isdrv[a[i]] = 1
    n = split(labels, a, " "); for (i = 1; i <= n; i++) islab[a[i]] = 1
}
FNR == 1 {
    if (fname != "") endfile()
    fname = FILENAME; hd = buf = hbuf = ""; seen = filex = table = stem = ns = 0
    split("", excused); split("", said); split("", all); split("", allst)
}
/# driver-names: [^ ]+ [^ ]+ [^ ]+/ { excused[FNR] = 1; filex = 1 }
{
    l = $0
    if (hd != "") {
        t = l; sub(/^\t+/, "", t)
        if (t == hd) { place("table", hbuf, hat, 3, 0); hd = hbuf = "" } else hbuf = hbuf " " l
        next
    }
    if (l ~ /^[ \t]*#/) l = ""; else sub(/[ \t]#[ \t].*$/, "", l)
    if (buf == "") at = FNR
    if (l ~ /\\$/) { sub(/\\$/, "", l); buf = buf l " "; next }
    buf = buf l; q = buf
    if (buf ~ /^[ \t]*((export|readonly|local)[ \t]+)?[A-Za-z_][A-Za-z0-9_]*="[^"]*$/ && gsub(/"/, "", q) == 1) { buf = buf " "; next }   # a value over lines
    line = buf; buf = ""
    if (line ~ /drivers\.inc"/) table = 1
    if (line ~ /main_["']?[$%]/) stem = 1
    if (line ~ /(^|[^A-Za-z0-9_])drv_seen /) { seen = 1; next }
    if (match(line, /<<-?[ \t]*['"\\]?[A-Za-z_]+/)) { hd = substr(line, RSTART, RLENGTH); gsub(/[<'" \t\\-]/, "", hd); hat = at }
    listed = 0; rest = line
    while (match(rest, /(^|[^A-Za-z0-9_])for[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]+in[ \t][^;]*/)) {
        f = substr(rest, RSTART, RLENGTH); rest = substr(rest, RSTART + RLENGTH)
        if (place("for", f, at, 2, 1)) listed = 1
    }
    if (listed) next
    if (assigns(line)) place("value", line, at, 2, 1)   # whole first: a value may hold a separator
    n = split(line, a, /&&|\|\||[;|]/)
    for (i = 1; i <= n; i++) if (assigns(a[i])) place("value", a[i], at, 2, 1); else place("command", a[i], at, 3, 0)
}
END { if (fname != "") endfile() }
AWK
DRV=$(drivers | tr '\n' ' ')
LAB=$(for d in $(drivers); do drv "$d" label; done | tr '\n' ' ')
lists() { awk -v drivers="$DRV" -v labels="$LAB" -v lists="$1" -f "$T/lists.awk" /dev/null $(cat "$2"); }
# driver-names: the spellings the reader must know, one file each: `== <what it reports, + between two, or clean> <name>`
cat > "$T/fx" <<'FX'
== for names
for d in main_win main_cx; do echo "$d"; done
== for paths
x=1; for f in src/main.cyr src/main_win.cyr; do echo "$f"; done
== for labelled
for p in pe:src/main_win.cyr cx:src/main_cx.cyr; do echo "$p"; done
== for pairs
    for p in "main_aarch64 cc_aarch64" "main_cx cc_cx"; do set -- $p; done
== for over_lines
for f in src/main_win.cyr \
         src/main_cx.cyr; do echo "$f"; done
== for,-by-stem stems
for f in aarch64 win cx; do
    "$CC" < "src/main_$f.cyr" > "$T/$f"
done
== for,-by-stem braced_stems
for f in win cx; do cat "src/main_${f}.cyr"; done
== for,-by-stem+file stems_by_function
mk() { "$CC" < "src/main_$1.cyr" > "$T/$1"; }
for f in aarch64 win cx aarch64_native x86_macho; do mk "$f"; done
== value,-by-stem+file stems_by_variable
FORKS="aarch64 win cx aarch64_native"
for f in $FORKS; do "$CC" < "src/main_$f.cyr" > "$T/$f"; done
== value,-by-stem stems_by_set
set -- aarch64 win cx
for f; do "$CC" < "src/main_$f.cyr"; done
== command,-by-stem stems_by_pipe
printf '%s\n' aarch64 win cx | while read -r f; do cat src/main_"$f".cyr; done
== table,-by-stem stems_by_rows
while read -r f; do cat "src/main_$f.cyr"; done <<'EOF'
aarch64
win
cx
EOF
== file stems_by_calls
mk() { "$CC" < "src/main_$1.cyr" > "$T/$1"; }
mk aarch64; mk win
mk cx
mk x86_macho
== for,-by-label labels
. "$ROOT/tests/gates/drivers.inc"
for l in x86 a64 win cx; do "$T/$l" < p.cyr; done
== value,-by-label labels_by_variable
. "$ROOT/tests/gates/drivers.inc"
LEGS="x86 a64 win cx"
for l in $LEGS; do "$T/$l" < p.cyr; done
== value variable
DRIVERS="main_win main_cx"
== value variable_over_lines
FORKS="main_win.cyr
main_cx.cyr"
== value exported
export DRIVERS="main_win main_cx"
== value second_on_its_line
x=1; if true; then DRIVERS="main_win main_cx"; fi
== value with_separators
LEGS="main_win|w;main_cx|c"
== value set
set -- main_win main_cx
== command listing
n=$(ls src/main.cyr src/main_win.cyr src/main_cx.cyr | wc -l)
== table rows
while read -r d; do echo "$d"; done <<'EOF'
main_win
main_aarch64
main_cx
EOF
== file four_builds
"$CC" < src/main_win.cyr > "$T/w"
"$CC" < src/main_cx.cyr > "$T/c"
"$CC" < src/main_aarch64.cyr > "$T/a"
"$T/a" < src/main_aarch64_native.cyr > "$T/n"
== for reasonless
# driver-names: because
for d in main_win main_cx; do echo "$d"; done
== clean derived
for d in $(drivers here=direct driver!=main); do echo "$d"; done
== clean one
for d in main_cx programs/cxvm.cyr; do echo "$d"; done
== clean comment
# for d in main_win main_cx; do
x=1   # for d in main_win main_cx main_aarch64
== clean chain
"$CC" < src/main_aarch64.cyr > a && ./a < src/main_aarch64_macho.cyr > m && "$CC" < src/main_x86_macho.cyr > x
== clean three_legs
"$CC" < src/main_win.cyr > "$T/w"
"$CC" < src/main_cx.cyr > "$T/c"
"$CC" < src/main_aarch64.cyr > "$T/a"
== clean own_labels
for l in x86 a64 win cx; do "$T/$l" < p.cyr; done
== clean stems_of_something_else
for f in aarch64 win cx; do echo "$f"; done
== clean seen
"$CC" < src/main_win.cyr > "$T/w"
"$CC" < src/main_cx.cyr > "$T/c"
"$CC" < src/main_aarch64.cyr > "$T/a"
"$T/a" < src/main_aarch64_native.cyr > "$T/n"
drv_seen g main main_win main_cx main_aarch64 main_aarch64_native main_x86_macho main_aarch64_macho || fail=1
== clean excused
# driver-names: made-up files, no drivers
for d in main_win main_cx; do echo "$d"; done
== clean other_words
for d in domain_win main_window.cyr my-main_cx "$main_win"; do echo "$d"; done
FX
mkdir "$T/fxd"
awk -v d="$T/fxd" '/^== / { f = d "/" $3; print $2, $3 > (d "/.want"); next } { print > f }' "$T/fx"
nfx=0
while read -r want name; do
    nfx=$((nfx + 1)); echo "$T/fxd/$name" > "$T/one"
    got=$(lists 0 "$T/one" | sed 's/^[^:]*:[0-9]*: \([^:]*\):.*/\1/; s/ /-/g' | tr '\n' ' ')
    if [ "$want" = clean ]; then w=""; else w="$(echo "$want" | tr + ' ') "; fi
    if [ "$got" = "$w" ]; then ok "L1 $name: $want"; else bad "L1 $name: reported '$got', want '$w'"; fi
done < "$T/fxd/.want"
[ "$nfx" -ge 34 ] || bad "L1: only $nfx fixtures (floor 34)"
find tests/gates -name '*.sh' | sort > "$T/gates"
find programs/checks -name '*.cyr' | sort > "$T/checks"
find scripts -name '*.sh' | sort > "$T/scripts"
{ lists 0 "$T/gates"; lists 0 "$T/checks"; lists 1 "$T/scripts"; } > "$T/found"
while IFS= read -r l; do bad "L2 $l"; done < "$T/found"
ng=$(wc -l < "$T/gates" | tr -d ' '); xargs grep -l 'tests/gates/drivers\.inc"$' < "$T/gates" > "$T/users"
nu=$(wc -l < "$T/users" | tr -d ' ')
if [ "$ng" -lt 700 ] || [ "$nu" -lt 40 ]; then bad "L2: read $ng gates, $nu of them on tests/gates/drivers.inc (floors 700 / 40): the scan reads nothing"
elif [ ! -s "$T/found" ]; then ok "L2 no literal driver list in $ng gates, the check driver and scripts/; $nu gates take theirs from tests/gates/drivers.inc"; fi

# ── W: a PE run through the helper runs in the gate's own prefix ────────────────────────────────
nw=0
# Whatever names stand before WINEPREFIX: the reader took A to Z alone, no `_` and no digit. CHANGELOG [6.8.6]
own_prefix() { grep -qE 'export ([A-Z_0-9]+="?[^ ]*"? )*WINEPREFIX=' "$1" && grep -qE "trap '[^']*_wine_down " "$1"; }
printf '%s\n' 'export XDG_CACHE_HOME="$T/c" CC64="$CC" WINEPREFIX="$T/wp"' "trap '_wine_down \"\$T/wp\"' EXIT" > "$T/w1"
own_prefix "$T/w1" || bad "W the reader does not see a WINEPREFIX exported behind XDG_CACHE_HOME and CC64"
while IFS= read -r g; do
    sed 's/^[[:space:]]*#.*//' "$g" > "$T/code"
    grep -qE '(^|[^a-z_])drv_(run|legs) ' "$T/code" || continue
    grep -qE '(^|[^a-z_])drv_run |drv_legs "[^"]*"( \|\||$)' "$T/code" || continue   # `here`: no PE is run
    if grep -qE 'drv_legs "[^"]*" runs!=wine' "$T/code"; then continue; fi
    nw=$((nw + 1))
    if own_prefix "$T/code"; then :
    else bad "W $g runs a PE through tests/gates/drivers.inc and does not export a WINEPREFIX of its own, or has no _wine_down in its EXIT trap"; fi
done < "$T/users"
if [ "$nw" -ge 6 ]; then ok "W the $nw gates that can run a PE through the helper were read"; else bad "W only $nw gates that can run a PE through the helper (floor 6)"; fi

# ── D: the document that shows the source tree ──────────────────────────────────────────────────
r0=$GATE_FAILS; nf=0; A=docs/architecture/cyrius.md
for f in "$A"; do
    for d in $(drivers); do grep -qE "(^|[^A-Za-z0-9_])$d\.cyr" "$f" || bad "D1 $f does not name src/$d.cyr"; done
    for b in src/backend/*/; do grep -qF "${b#src/}" "$f" || bad "D2 $f does not name $b"; done
done
for f in src/backend/*/*.cyr; do
    nf=$((nf + 1)); b=${f%/*}; s=${f##*/}
    grep -F "| \`$b/\` |" "$A" | grep -qF "\`${s%.cyr}\`" || bad "D3 $A: the row of $b/ does not name ${s%.cyr}"
done
[ "$nf" -ge 20 ] || bad "D3 only $nf files under src/backend/ (floor 20)"
[ "$GATE_FAILS" = "$r0" ] && ok "D the source tree in $A has the $n drivers, the backends and their $nf files"

# ── S: a missing emulator is no failure ─────────────────────────────────────────────────────────
# emulated <list of gates>: a line for each drv_cc / drv_emit of a loop's driver, when the loop's selector lets one
# through that needs an emulator: `ok`, or `<gate>:<line>: <driver>` when its 77 is not kept or not read
emulated() {
    while IFS= read -r g; do
        rd=0; if grep -qE '(= 77 \]|^ *77\))' "$g"; then rd=1; fi   # a test, or a `case` arm
        sed 's/^[[:space:]]*#.*//' "$g" | awk '
            /(^|[ ;])for [A-Za-z0-9_]+ in .*\$\((drivers|drv_distinct)/ {
                v = $0; sub(/.*for /, "", v); sub(/ in .*/, "", v)
                s = $0; sub(/.* in /, "", s); sub(/; *do.*/, "", s); sel[v] = s }
            /drv_(cc|emit) "\$[A-Za-z0-9_]+"/ {
                v = $0; sub(/.*drv_(cc|emit) "\$/, "", v); sub(/".*/, "", v)
                if (v in sel) print FNR, ($0 ~ /\|\| *[A-Za-z0-9_]+=\$\?/), sel[v] }' > "$T/builds"
        while read -r at kept s; do
            for d in $(echo "$s" | grep -oE '\$\((drivers|drv_distinct)[^)]*\)' | sed 's/^\$(//; s/)$//' | while read -r f a; do
                    # shellcheck disable=SC2086 # the selector's words
                    case $a in *[!A-Za-z0-9_=!\ -]*) drivers ;; *) $f $a ;; esac; done); do
                case $(drv "$d" here) in direct | none) continue ;; esac
                if [ "$kept$rd" = 11 ]; then echo ok; else echo "$g:$at: $d"; fi
            done
        done < "$T/builds"
    done < "$1"
}
em=$(drivers here!=direct here!=none | head -1)
printf 'for d in $(drivers here!=none); do\n    drv_cc "$d" "$T" || { bad "$DRV_WHY"; continue; }\ndone\n[ "$rc" = 77 ]\n' > "$T/s1.sh"
printf 'for d in $(drivers here=direct); do\n    drv_cc "$d" "$T" || exit 1\ndone\nfor k in $(drivers runs!=none); do\n    rc=0; drv_emit "$k" "$T" || rc=$?\n    if [ "$rc" = 77 ]; then continue; fi\ndone\n' > "$T/s2.sh"
printf 'for d in $(drivers sample=yes) $(drivers backend=aarch64); do\n    if drv_cc "$d" "$T"; then :; else bad "$DRV_WHY"; fi\ndone\n' > "$T/s3.sh"
printf '%s\n' "$T/s1.sh" "$T/s2.sh" "$T/s3.sh" > "$T/s.list"
got=$(emulated "$T/s.list" | tr '\n' ' ')
if [ "$got" = "$T/s1.sh:2: $em ok $T/s3.sh:2: $em " ]; then ok "S1 a 77 taken for a failure is found, one that is kept and read is not"; else bad "S1 the reader says: $got"; fi
grep -vx "tests/gates/toolchain/$G.sh" "$T/users" > "$T/others"   # F2 above asks for the emulator itself
emulated "$T/others" > "$T/em"
r0=$GATE_FAILS
grep -vx ok "$T/em" > "$T/em.bad" || true
while IFS= read -r l; do bad "S2 $l needs an emulator, and the 77 that says there is none is taken for a failure"; done < "$T/em.bad"
nb=$(wc -l < "$T/em" | tr -d ' ')
[ "$nb" -ge 8 ] || bad "S2 only $nb builds of a compiler that needs an emulator were read (floor 8)"
[ "$GATE_FAILS" = "$r0" ] && ok "S2 the $nb builds of a compiler that needs an emulator skip without it"

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ "$SKIPS" != 0 ]; then echo "SKIP: $G: $SKIPS leg(s) could not run here (named above); the $GATE_ROWS rows that ran are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: $n drivers, every one in the table with its facts measured, and no gate lists them by hand"
