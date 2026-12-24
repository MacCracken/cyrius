# tests/gates/drivers.inc — the compiler drivers (src/main*.cyr) and what a gate must know about each. A gate
# sources it once ROOT is set, beside gate.inc:
#
#   . "$ROOT/tests/gates/drivers.inc"
#
# The set of drivers is src/main*.cyr itself. The table below gives each one its facts, and sourcing this file
# compares the two: a driver without a row, or a row without a driver, ends the gate with a FAIL line and exit 1.
# So a new driver is in every gate that loops over them from the day its row is written, and in none silently.
#
#   drivers [<fact>=<value> | <fact>!=<value>]...
#                          the drivers holding every fact given (all of them with none), one per line, in the
#                          table's order. A selector that names no fact, or that matches no driver, prints one
#                          word no driver has (`drivers-inc:<why>`), so a `for` over it goes red, never idle
#   drv_distinct <fact>    one driver for each distinct value of the fact, the first in the table: `target` for
#                          every output format, `backend` for every backend
#   drv <driver> <fact>    one fact
#   drv_cc <driver> <dir>  build the driver as a compiler that runs on this box: <dir>/<driver>, a file to
#                          execute (for an emulated one a script that runs <dir>/<driver>.bin under the
#                          emulator). `main` is $CC
#   drv_emit <driver> <dir>
#                          <dir>/<driver>.emit, a compiler that runs on this box and writes what <driver> writes:
#                          drv_cc's where the driver runs here, else `by` under `env` (a Mac's compiler never
#                          runs here, and the cross under CYRIUS_MACHO=1 writes its Mach-O)
#   drv_image <driver> <dir> <out>
#                          the driver compiled for its own host, into <out>: `by` under `env`
#   drv_legs <dir> [here] [<fact>=<value> | <fact>!=<value>]...
#                          the drivers holding every fact given, each as a compiler this box can run, one line
#                          each in <dir>/legs:
#                              <label>|<the file to execute>|<driver>
#                          drv_cc's, labelled with the driver's label; and, without `here`, the driver compiled by
#                          itself for the system its output runs on, under that system's emulator, labelled
#                          <label>@<emulator> (cycc.exe under wine, the aarch64 cycc_aarch64 under qemu). What
#                          this box cannot run is in <dir>/legs.skip, `<label>: <what is missing>`; a driver that
#                          cannot compile itself yet has no such leg and a drv_notyet_row; rc 0, or 1 when a driver
#                          does not build (DRV_WHY). A wine leg needs what drv_run's does
#   drv_runs <driver>      can this box run what the driver writes? 0, or 77 with the missing program in DRV_WHY
#   drv_leg <driver> <dir> drv_cc, then drv_runs: 0, <dir>/<driver> compiles and this box runs what it writes; else
#                          their 1 or 77 and DRV_WHY. For one leg beside a gate's others. CHANGELOG [6.8.2]
#   drv_run <driver> <dir> <program> [args]
#                          run <program>, which the driver wrote, on this box, for DRV_TIMEOUT seconds at most
#                          (default 120); its exit code. A PE needs the gate's own WINEPREFIX exported (and
#                          `_wine_down` in its EXIT trap, as any gate that runs wine) and refuses without one
#   drv_seen <gate> <driver>...
#                          for a gate whose legs differ too much for one loop: the drivers it has covered. A
#                          driver not among them is a FAIL line and rc 1
#
#   drv_notyet <driver|label> <stderr file>
#                          0 when that compile failed only at what the driver's target does not have YET, said in
#                          DRV_WHY: emitters its backend has not written (the compiler names each, `the <arch>
#                          backend cannot compile this yet: X is not written`, and only when the program has no
#                          error of its own; no compiler prints that line since 6.8.2, so a port that wants these
#                          rows prints it itself), or lib/ with no system-call peer for its Linux. A gate's row prints
#                          it through `drv_notyet_row` and is no verdict; nothing is listed anywhere, so the row runs
#                          on the day the emitter is written. 1: a failure like any other. With `-` for the file:
#                          is the peer missing (a program that includes lib/ and has errors of its own).
#                          A backend that ships has nothing it may lack: its missing emitter or peer is a `  FAIL:`
#                          line here and 1, so the gate's own row for a failed compile is red too. It ships when
#                          cyrius.cyml's `[release]` lists name the compiler of one of its drivers, `cycc` and what
#                          follows `main` (src/main_cx.cyr is cycc_cx); one that is left out may still wait.
#                          CHANGELOG [6.8.2]
#   drv_notyet_row <row>   print `  NOT YET: <row>: <DRV_WHY>` and count it in DRV_NOTYET. DRV_NOTYET_SAID, empty with
#                          none, is what the gate's PASS line ends with: a green line never claims such a row. The
#                          reason is drv_notyet's, said once: a gate that brings its own, or has one allowed row and
#                          prints two, ends here, exit 1
#
#   drv_wrote <driver|label> <rc> <image> <stderr file> <row>
#                          did a compile that is to write an image do its part: 0 it did, DRV_IMAGE is 1; or it stopped
#                          only at what its target has not got yet: 0, DRV_IMAGE is 0, the row is printed, and what
#                          the compiler said of it is taken out of the file: what the front end said of the program
#                          is left, and is held to as on any other target. 1: a failure
#
#   The drv_cc / drv_emit / drv_image rcs: 0 done, 1 the build failed (DRV_WHY says what), 77 this box cannot run
#   that compiler (DRV_WHY names what is missing). They build with $CC, else $CYCC, else build/cycc, from ROOT.
#   A driver built once in <dir> is not built again.
#
# THE FACTS, one column each
#   driver   src/<driver>.cyr
#   label    its short name in a row or a fixture (tests/fixtures/dead_code_floor.txt)
#   backend  the src/backend/<backend>/ it includes: what its shared code asks the questions of
#   host     the system its own image runs on
#   target   the image it writes when nothing asks for another
#   here     how it runs on this box when built for it: direct, an emulator, or none (a Mac)
#   runs     how a program it writes runs on this box: direct, an emulator, wine, cxvm, or none
#   by env   the driver, and the variable (`-` for none), that compile it for its own host. Where env is not `-`
#            that pair is also a second compiler for the same image format (CYRIUS_TARGET_WIN=1 on main)
#   sample   yes: one of the two a gate takes when what it checks is the shared front end's and "a second
#            backend" is enough — one with registers of another architecture, one with none. A new driver
#            does not join them, so such a gate does not grow with the list
#
# TO ADD A DRIVER: write its row. tests/gates/toolchain/driver_list_once.sh measures the facts against what
# the driver's source includes and what its builds write, and keeps literal driver lists out of the gates.
# A program that emulates a new target's output goes in `drv_runs` / `drv_run` when it is no qemu-<arch>.
#
# Named .inc, not .sh, as gate.inc is. POSIX sh, and safe under `set -eu` and `bash -eo pipefail`.
# CHANGELOG [6.8.1]
_DRV_FACTS="driver label backend host target here runs by env sample"
_DRV_TABLE="
main                 x86   x86      linux-x86_64    elf-x86_64     direct        direct        main          -                   -
main_aarch64         a64   aarch64  linux-x86_64    elf-aarch64    direct        qemu-aarch64  main          -                   yes
main_aarch64_native  a64n  aarch64  linux-aarch64   elf-aarch64    qemu-aarch64  qemu-aarch64  main_aarch64  -                   -
main_win             win   x86      windows-x86_64  pe-x86_64      direct        wine          main          CYRIUS_TARGET_WIN=1 -
main_x86_macho       x86m  x86      macos-x86_64    macho-x86_64   none          none          main          CYRIUS_MACHO=1      -
main_aarch64_macho   a64m  aarch64  macos-aarch64   macho-aarch64  none          none          main_aarch64  CYRIUS_MACHO_ARM=1  -
main_riscv64         rv64  riscv64  linux-x86_64    elf-riscv64    direct        qemu-riscv64  main          -                   -
main_cx              cx    cx       linux-x86_64    cyx            direct        cxvm          main          -                   yes
"
DRV_WHY=""
DRV_IMAGE=0
DRV_NOTYET=0
DRV_NOTYET_SAID=""
_DRV_WAITS=""   # the reason drv_notyet allowed last, until a row has said it

# One row's words are $1..$10 in the two loops below, in _DRV_FACTS's order.
_drv_fact() {   # <fact> <the row's ten words> -> the word; rc 1 for no such fact
    case $1 in
        driver) echo "$2" ;; label) echo "$3" ;; backend) echo "$4" ;; host) echo "$5" ;; target) echo "$6" ;;
        here) echo "$7" ;; runs) echo "$8" ;; by) echo "$9" ;; env) echo "${10}" ;; sample) echo "${11}" ;;
        *) return 1 ;;
    esac
}

drv() {
    while read -r _drv_n _drv_rest; do
        if [ "$_drv_n" = "$1" ] && [ -n "$_drv_n" ]; then
            # shellcheck disable=SC2086 # the row's words
            _drv_fact "$2" "$_drv_n" $_drv_rest && return 0
            echo "FAIL: drivers.inc: no fact '$2' (the facts: $_DRV_FACTS)" >&2
            return 1
        fi
    done <<EOF
$_DRV_TABLE
EOF
    echo "FAIL: drivers.inc: no driver '$1'" >&2
    return 1
}

drivers() {
    _drv_some=0
    while read -r _drv_n _drv_rest; do
        if [ -z "$_drv_n" ]; then continue; fi
        _drv_take=1
        for _drv_sel in "$@"; do
            case $_drv_sel in
                *!=*) _drv_f=${_drv_sel%%!=*}; _drv_want=${_drv_sel#*!=}; _drv_not=1 ;;
                *=*) _drv_f=${_drv_sel%%=*}; _drv_want=${_drv_sel#*=}; _drv_not=0 ;;
                *) echo "drivers-inc:bad-selector:$_drv_sel"; return 1 ;;
            esac
            # shellcheck disable=SC2086
            _drv_v=$(_drv_fact "$_drv_f" "$_drv_n" $_drv_rest) || { echo "drivers-inc:no-such-fact:$_drv_f"; return 1; }
            if [ "$_drv_v" = "$_drv_want" ]; then _drv_eq=1; else _drv_eq=0; fi
            if [ "$_drv_eq" = "$_drv_not" ]; then _drv_take=0; fi
        done
        if [ "$_drv_take" = 1 ]; then echo "$_drv_n"; _drv_some=1; fi
    done <<EOF
$_DRV_TABLE
EOF
    if [ "$_drv_some" = 0 ]; then echo "drivers-inc:no-driver-has:$(echo "$*" | tr ' ' ,)"; return 1; fi
    return 0
}

drv_distinct() {
    _drv_had=" "
    for _drv_d in $(drivers); do
        _drv_v=$(drv "$_drv_d" "$1") || { echo "drivers-inc:no-such-fact:$1"; return 1; }
        case $_drv_had in *" $_drv_v "*) continue ;; esac
        _drv_had="$_drv_had$_drv_v "
        echo "$_drv_d"
    done
}

# _drv_build <compiler> <env or -> <driver> <out>
_drv_build() {
    _drv_e=$2; if [ "$_drv_e" = - ]; then _drv_e=; fi
    # shellcheck disable=SC2086 # no variable is no word
    if ( cd "$ROOT" && env $_drv_e "$1" < "src/$3.cyr" > "$4.new" 2> "$4.err" ) && [ -s "$4.new" ]; then
        chmod +x "$4.new" && mv "$4.new" "$4"
        return
    fi
    DRV_WHY="src/$3.cyr does not build: $(grep -a -m1 error "$4.err" || true)"
    rm -f "$4.new"
    return 1
}

drv_cc() {
    if [ -x "$2/$1" ]; then return 0; fi
    _drv_h=$(drv "$1" here) || { DRV_WHY="no driver '$1'"; return 1; }
    case $_drv_h in
        none) DRV_WHY="src/$1.cyr runs on $(drv "$1" host) only"; return 77 ;;
        direct)
            _drv_c=${CC:-${CYCC:-build/cycc}}
            case $_drv_c in /*) ;; *) _drv_c="$ROOT/$_drv_c" ;; esac
            if [ ! -x "$_drv_c" ]; then DRV_WHY="no compiler at $_drv_c"; return 1; fi
            if [ "$1" = main ]; then ln -s "$_drv_c" "$2/main"; return; fi
            _drv_build "$_drv_c" - "$1" "$2/$1" ;;
        *)
            if ! command -v "$_drv_h" > /dev/null 2>&1; then DRV_WHY="$_drv_h is not installed"; return 77; fi
            drv_cc "$(drv "$1" by)" "$2" || return
            _drv_build "$2/$(drv "$1" by)" "$(drv "$1" env)" "$1" "$2/$1.bin" || return
            printf '#!/bin/sh\nexec %s "%s" "$@"\n' "$(drv "$1" here)" "$2/$1.bin" > "$2/$1"
            chmod +x "$2/$1" ;;
    esac
}

drv_emit() {
    if [ -x "$2/$1.emit" ]; then return 0; fi
    if [ "$(drv "$1" here)" != none ]; then
        drv_cc "$1" "$2" || return
        ln -s "$2/$1" "$2/$1.emit"
        return
    fi
    drv_cc "$(drv "$1" by)" "$2" || return
    printf '#!/bin/sh\n%s exec "%s" "$@"\n' "$(drv "$1" env)" "$2/$(drv "$1" by)" > "$2/$1.emit"
    chmod +x "$2/$1.emit"
}

drv_image() {
    drv_cc "$(drv "$1" by)" "$2" || return
    _drv_build "$2/$(drv "$1" by)" "$(drv "$1" env)" "$1" "$3"
}

# _drv_wine <dir>: <dir>/wine.sh, what runs a PE: in the gate's own prefix, wine's HOME and caches under <dir>
_drv_wine() {
    if [ -x "$1/wine.sh" ]; then return 0; fi
    mkdir -p "$1/winehome"
    cat > "$1/wine.sh" <<EOF
#!/bin/sh
[ -n "\${WINEPREFIX:-}" ] || { echo "FAIL: drivers.inc: a PE to run, and the gate exports no WINEPREFIX of its own" >&2; exit 1; }
export HOME="$1/winehome" XDG_CACHE_HOME="$1/winehome/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
exec wine "\$@"
EOF
    chmod +x "$1/wine.sh"
}

drv_legs() {
    _drv_dir=$1; shift
    _drv_own=1
    if [ "${1:-}" = here ]; then _drv_own=0; shift; fi
    : > "$_drv_dir/legs"
    : > "$_drv_dir/legs.skip"
    _drv_l=$(drivers here!=none "$@") || { DRV_WHY="no such drivers: $_drv_l"; return 1; }
    for _drv_g in $_drv_l; do
        _drv_rc=0
        drv_cc "$_drv_g" "$_drv_dir" || _drv_rc=$?
        case $_drv_rc in
            0) echo "$(drv "$_drv_g" label)|$_drv_dir/$_drv_g|$_drv_g" >> "$_drv_dir/legs" ;;
            77) echo "$(drv "$_drv_g" label): $DRV_WHY" >> "$_drv_dir/legs.skip" ;;
            *) return 1 ;;
        esac
    done
    if [ "$_drv_own" = 0 ]; then return 0; fi
    _drv_l=$(drivers here=direct runs!=direct runs!=cxvm "$@") || return 0   # none of them has one
    for _drv_g in $_drv_l; do
        _drv_r=$(drv "$_drv_g" runs)
        _drv_l="$(drv "$_drv_g" label)@$_drv_r"
        if ! drv_runs "$_drv_g"; then echo "$_drv_l: $DRV_WHY" >> "$_drv_dir/legs.skip"; continue; fi
        if [ "$_drv_r" = wine ]; then _drv_o="$_drv_dir/$_drv_g.exe"; _drv_wine "$_drv_dir"; _drv_r="\"$_drv_dir/wine.sh\""
        else _drv_o="$_drv_dir/$_drv_g.own"; fi
        if ! _drv_build "$_drv_dir/$_drv_g" - "$_drv_g" "$_drv_o"; then
            if drv_notyet "$_drv_g" "$_drv_o.err"; then drv_notyet_row "$_drv_l: its own source"; continue; fi
            return 1
        fi
        printf '#!/bin/sh\nexec %s "%s" "$@"\n' "$_drv_r" "$_drv_o" > "$_drv_dir/$_drv_g@"
        chmod +x "$_drv_dir/$_drv_g@"
        echo "$_drv_l|$_drv_dir/$_drv_g@|$_drv_g" >> "$_drv_dir/legs"
    done
}

drv_runs() {
    _drv_r=$(drv "$1" runs) || return 1
    case $_drv_r in
        direct | cxvm) return 0 ;;
        none) DRV_WHY="a $(drv "$1" target) program runs on $(drv "$1" host) only"; return 77 ;;
        *) if command -v "$_drv_r" > /dev/null 2>&1; then return 0; fi
           DRV_WHY="$_drv_r is not installed"; return 77 ;;
    esac
}

drv_leg() {
    drv_cc "$1" "$2" || return
    drv_runs "$1"
}

drv_run() {
    _drv_r=$(drv "$1" runs) || return 1
    _drv_dir=$2; _drv_p=$3; shift 3
    case $_drv_r in
        none) return 77 ;;
        direct) if [ ! -x "$_drv_p" ]; then chmod +x "$_drv_p"; fi
                timeout "${DRV_TIMEOUT:-120}" "$_drv_p" "$@" ;;
        cxvm)
            if [ ! -x "$_drv_dir/cxvm" ]; then
                drv_cc main "$_drv_dir" || return 1
                ( cd "$ROOT" && "$_drv_dir/main" < programs/cxvm.cyr > "$_drv_dir/cxvm.new" 2> "$_drv_dir/cxvm.err" ) || return 1
                chmod +x "$_drv_dir/cxvm.new" && mv "$_drv_dir/cxvm.new" "$_drv_dir/cxvm"
            fi
            timeout "${DRV_TIMEOUT:-120}" "$_drv_dir/cxvm" "$_drv_p" "$@" ;;
        wine)
            case $_drv_p in *.exe) ;; *) cp "$_drv_p" "$_drv_p.exe"; _drv_p="$_drv_p.exe" ;; esac
            _drv_wine "$_drv_dir"
            timeout "${DRV_TIMEOUT:-120}" "$_drv_dir/wine.sh" "$_drv_p" "$@" ;;
        *) if [ ! -x "$_drv_p" ]; then chmod +x "$_drv_p"; fi
           timeout "${DRV_TIMEOUT:-120}" "$_drv_r" "$_drv_p" "$@" ;;
    esac
}

# _drv_manifest: the compilers a release has, from $ROOT/cyrius.cyml, into _DRV_SHIPS; 1 when cycc is not among them
_drv_manifest() {
    _DRV_SHIPS=$(awk '/^\[/ { r = /^\[release\]/ } r && ($1 == "bins" || $1 == "cross_bins") { gsub(/.*=|\[|\]|"|,/, " "); print }' \
        "$ROOT/cyrius.cyml" 2> /dev/null | tr '\n' ' ')
    case " $_DRV_SHIPS " in *" cycc "*) return 0 ;; esac
    return 1
}

# _drv_ships <backend>
_drv_ships() {
    for _drv_s in $(drivers "backend=$1"); do
        case " $_DRV_SHIPS " in *" cycc${_drv_s#main} "*) return 0 ;; esac
    done
    return 1
}

drv_notyet() {
    _drv_lacks "$@" || return 1
    if _drv_ships "$_drv_b"; then
        echo "  FAIL: $DRV_WHY; cyrius.cyml ships the $_drv_b compiler, so nothing waits for it"
        return 1
    fi
    _DRV_WAITS=$DRV_WHY
}

# _drv_lacks <driver|label> <stderr file>: drv_notyet, of a backend that ships too
_drv_lacks() {
    _drv_d=$1
    case $_drv_d in main*) ;; *) _drv_d=$(drivers "label=$1") || return 1 ;; esac
    _drv_b=$(drv "$_drv_d" backend) || return 1
    _drv_n=0
    if [ "$2" != - ]; then
        _drv_n=$(grep -ac '^error' "$2" || true)
        if [ "$_drv_n" = 0 ]; then return 1; fi
        _drv_u="^error:.*: the $_drv_b backend cannot compile this yet: \\(.*\\) is not written\$"
        if [ "$(grep -ac "$_drv_u" "$2" || true)" = "$_drv_n" ]; then
            DRV_WHY="the $_drv_b backend has not written $_drv_n emitter(s) it needs, $(sed -n "/$_drv_u/{s//\\1/p;q;}" "$2") first"
            return 0
        fi
        if [ "$(grep -ac '^error:lib/' "$2" || true)" != "$_drv_n" ]; then return 1; fi
    fi
    _drv_a=$(drv "$_drv_d" target)
    case $_drv_a in elf-*) _drv_a=lib/syscalls_${_drv_a#elf-}_linux.cyr ;; *) return 1 ;; esac
    if [ -f "$ROOT/$_drv_a" ]; then return 1; fi
    DRV_WHY="lib/ has no system calls for it: no $_drv_a"
    return 0
}

drv_notyet_row() {
    if [ -z "$_DRV_WAITS" ] || [ "$DRV_WHY" != "$_DRV_WAITS" ]; then echo "FAIL: drivers.inc: a NOT YET row that drv_notyet did not allow: $1: $DRV_WHY"; exit 1; fi
    _DRV_WAITS=""   # one row for each: a later one needs a drv_notyet of its own
    DRV_NOTYET=$((DRV_NOTYET + 1))
    DRV_NOTYET_SAID="; $DRV_NOTYET row(s) NOT YET possible, named above"
    echo "  NOT YET: $1: $DRV_WHY"
}

drv_wrote() {
    DRV_IMAGE=1
    if [ "$2" = 0 ]; then [ -s "$3" ]; return; fi
    DRV_IMAGE=0
    drv_notyet "$1" "$4" || return 1
    drv_notyet_row "$5"
    # with no peer, lib/'s own calls of its wrappers are undefined too
    case $DRV_WHY in lib/*) _drv_u="^warning: undefined function 'sys_" ;; *) _drv_u='^$' ;; esac
    awk -v lib="$_drv_u" '/^error/ { x = 1; next } x && /^    / { next } { x = 0 } $0 !~ lib' "$4" > "$4.fe" && mv -f "$4.fe" "$4"
}

drv_seen() {
    _drv_g=$1; shift
    _drv_miss=""
    for _drv_d in $(drivers); do
        case " $* " in *" $_drv_d "*) ;; *) _drv_miss="$_drv_miss src/$_drv_d.cyr" ;; esac
    done
    if [ -z "$_drv_miss" ]; then return 0; fi
    echo "  FAIL: $_drv_g: no leg covers$_drv_miss (each driver has one here, or is named with the reason it has none)"
    return 1
}

# The table and the tree, compared as the file is sourced, and the release's list, read once.
_drv_bad=0
if [ -z "${ROOT:-}" ]; then echo "FAIL: tests/gates/drivers.inc: sourced before ROOT is set"; exit 1; fi
if ! _drv_manifest; then
    echo "FAIL: tests/gates/drivers.inc: cyrius.cyml's [release] lists do not name cycc: which compilers ship is not known"
    _drv_bad=1
fi
for _drv_d in "$ROOT"/src/main*.cyr; do
    _drv_d=${_drv_d##*/}; _drv_d=${_drv_d%.cyr}
    if ! drv "$_drv_d" driver > /dev/null 2>&1; then
        echo "FAIL: tests/gates/drivers.inc: src/$_drv_d.cyr is a driver with no row in the table: no gate covers it"
        _drv_bad=1
    fi
done
for _drv_d in $(drivers); do
    if [ ! -f "$ROOT/src/$_drv_d.cyr" ]; then
        echo "FAIL: tests/gates/drivers.inc: the table's row '$_drv_d' has no src/$_drv_d.cyr"
        _drv_bad=1
    fi
done
if [ "$_drv_bad" != 0 ]; then exit 1; fi
