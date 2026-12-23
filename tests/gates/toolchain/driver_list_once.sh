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
#   P   the table and the tree, on a scratch tree: the same set is silent; a planted src/main_zz.cyr, and a row
#       whose driver is gone, each end the gate that sources the file, naming it
#   F   the table's facts, measured for every driver: F1 the backend it includes, F2 the image it writes, F3 the
#       image it is itself, F4 what it writes runs here and exits 42 (a SKIP by name without the emulator)
#   H   the helpers: a selector that means nothing gives a word no driver has, never an empty loop; drv_seen
#       names what is missing; a PE is not run without the gate's own WINEPREFIX; a missing emulator is 77 / a
#       skip by name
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
# mutant: empty_loop tests/gates/drivers.inc - "echo \"drivers-inc:no-driver-has:$(echo \"$*\" | tr ' ' ,)\"; return 1" => "return 1" -> "H1 "
# mutant: shared_prefix tests/gates/drivers.inc _drv_wine "[ -n \"\\${WINEPREFIX:-}\" ] ||" => "true ||" -> "H4 "
# mutant: emulator_assumed tests/gates/drivers.inc drv_cc "DRV_WHY=\"$_drv_h is not installed\"; return 77" => ":" -> "H5 "
# mutant: no_teardown tests/gates/codegen/simd_iv_ops_every_target.sh - "trap '_wine_down \"$WP\"; rm -rf \"$T\"' EXIT" => "trap 'rm -rf \"$T\"' EXIT" -> "W tests/gates/codegen/simd_iv_ops_every_target.sh"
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
P="$T/p"; mkdir -p "$P/src"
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
n=0
for d in $(drivers); do
    n=$((n + 1))
    be=$(sed -n 's|^include "src/backend/\([a-z0-9_]*\)/.*|\1|p' "src/$d.cyr" | grep -vxE 'common|js|macho|pe' | sort -u | tr '\n' ' ')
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
        elif [ "$(drv "$d" runs)" != none ]; then echo "  SKIP: F4 $d: $DRV_WHY"; SKIPS=$((SKIPS + 1)); fi
    fi
    case $(drv "$d" host) in linux-*) want=elf ;; windows-*) want=pe ;; macos-*) want=macho ;; *) want="no-format-for" ;; esac
    want="$want-$(drv "$d" host | sed 's/^[a-z]*-//')"
    if ! drv_image "$d" "$T/cc" "$T/$d.img"; then bad "F3 $d: $DRV_WHY"
    elif [ "$(fmt "$T/$d.img")" = "$want" ]; then ok "F3 $d itself is $want, for $(drv "$d" host)"
    else bad "F3 $d: the table's host is $(drv "$d" host), its image $(fmt "$T/$d.img")"; fi
done
[ "$n" -ge 7 ] || bad "F: only $n drivers (floor 7)"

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
while IFS= read -r g; do
    sed 's/^[[:space:]]*#.*//' "$g" > "$T/code"
    grep -qE '(^|[^a-z_])drv_(run|legs) ' "$T/code" || continue
    grep -qE '(^|[^a-z_])drv_run |drv_legs "[^"]*"( \|\||$)' "$T/code" || continue   # `here`: no PE is run
    if grep -qE 'drv_legs "[^"]*" runs!=wine' "$T/code"; then continue; fi
    nw=$((nw + 1))
    if grep -qE 'export ([A-Z]+="?[^ ]*"? )*WINEPREFIX=' "$T/code" && grep -qE "trap '[^']*_wine_down " "$T/code"; then :
    else bad "W $g runs a PE through tests/gates/drivers.inc and does not export a WINEPREFIX of its own, or has no _wine_down in its EXIT trap"; fi
done < "$T/users"
if [ "$nw" -ge 6 ]; then ok "W the $nw gates that can run a PE through the helper were read"; else bad "W only $nw gates that can run a PE through the helper (floor 6)"; fi

if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ "$SKIPS" != 0 ]; then echo "SKIP: $G: $SKIPS leg(s) could not run here (named above); the $GATE_ROWS rows that ran are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: $n drivers, every one in the table with its facts measured, and no gate lists them by hand"
