#!/bin/sh
# cli_ships_dce.sh — 6.7.20; aarch64 and riscv64 Linux and arm64 macOS since 6.8.4, Intel macOS since 6.8.6. A CLI ships
# without the stdlib fns it never reaches wherever CYRIUS_DCE=1 takes them out: every builder that ships it for such a
# target sets the flag, for it and for no other bin, and every verb does in those bytes what it does in the plain ones.
#
# WHY. The CLI carries about 380 stdlib fns that it never reaches. The flag takes them out of x86_64, aarch64 and riscv64
# ELF and of both Mach-Os; in a PE it writes `nop`s over them, so that CLI is built without it.
# The builders: scripts/install.sh (`_tool_cc`, used by `_rebuild_stale` for --refresh-only and by `_build_tool` for a
# source install), release.yml's x86_64 and aarch64 jobs, the scripts/build-*-tarball.sh, both cyriusly setups, `cyrius
# pulsar` (row P3 of tests/gates/toolchain/cbt_self_builds_scrub_env.sh), and the check driver, so the rows that run the
# CLI run the bytes that ship. The archives themselves run in aarch64_tarball_ships_release_bins.sh and
# riscv64_tarball_installs.sh, and on pi, rv, ecb and ach in scripts/cross-os-selfhost.sh.
#
# ROWS
#   D1  for each format that the drivers write (tests/gates/drivers.inc; a new one is red until this gate knows it): the CLI's
#       code is shorter with the flag, by the bytes the note names and by 20,000 at least. For a PE the note says that the
#       code stays, and the file is no more than a page shorter: the day that changes, this row says that its builder wants
#       the flag
#   D2  x86_64, and aarch64 and riscv64 under qemu: every verb main() dispatches (derived as cli_args_never_dropped.sh axis 0
#       derives it, floor 30): `cyrius <verb> --help` prints the same with the same rc from both CLIs; and deps, build, run
#       and test in a throwaway project and CYRIUS_HOME do the same (outputs with timings masked, the files they write)
#   D3  install.sh: `_tool_cc` (the fn itself, over a stub ./build/cycc that logs) sets the flag for the CLI on every Linux,
#       and not for cyrfmt, nor for the CLI on Intel macOS and Windows; both of its callers pipe through it
#   D4  each line of release.yml and scripts/build-*-tarball.sh that builds the CLI, run over the stub: the flag is there for
#       the five targets of D1 that shrink, and not for the one that does not
#   D5  the setups' tool loops, extracted and run over the stub with CYRIUS_DCE=1 INHERITED and a `uname` that answers for
#       each machine: the CLI is built with the flag on every Linux, off elsewhere, and cyrfmt never
#   D6  the check driver: `--tool-path cyrius` / `--tool-path cyrfmt` in a tree whose build/cycc is a logging wrapper over
#       the real compiler: the CLI's compile saw the flag, cyrfmt's did not
# D3, D4 and D5 need a shell alone. On a machine other than x86_64 Linux, D1, D2 and D6 ask $CYCC, a compiler for that
# machine, about its own target. What this machine cannot run is named, and the gate exits 77. CHANGELOG [6.8.4]
#
# mutant: one_machine scripts/install.sh _tool_cc "[ \"$OS_SUFFIX\" = linux ]" => "[ \"$ARCH-$OS_SUFFIX\" = x86_64-linux ]" -> "D3 _tool_cc cyrius on aarch64 linux"
# mutant: every_system scripts/install.sh _tool_cc " && [ \"$OS_SUFFIX\" = linux ]" => "" -> "D3 _tool_cc cyrius on x86_64 macos"
# mutant: every_bin scripts/install.sh _tool_cc "[ \"$1\" = cyrius ] && " => "" -> "D3 _tool_cc cyrfmt on x86_64 linux"
# mutant: refresh_goes_round scripts/install.sh _rebuild_stale "| _tool_cc \"$target\" >" => "| ./build/cycc >" -> "D3 install.sh _rebuild_stale"
# mutant: x86_archive_plain .github/workflows/release.yml - "cat cbt/cyrius.cyr | CYRIUS_DCE=1 ./build/cycc >" => "cat cbt/cyrius.cyr | ./build/cycc >" -> "D4 x86_64 Linux"
# mutant: a64_archive_plain .github/workflows/release.yml - "cat cbt/cyrius.cyr | CYRIUS_DCE=1 ./build/cycc_aarch64 >" => "cat cbt/cyrius.cyr | ./build/cycc_aarch64 >" -> "D4 aarch64 Linux"
# mutant: rv_archive_plain scripts/build-linux-riscv64-tarball.sh - "CYRIUS_DCE=1 \"$WORK/cc_x\"" => "\"$WORK/cc_x\"" -> "D4 riscv64 Linux"
# mutant: mac_archive_plain scripts/build-macos-arm64-tarball.sh - "CYRIUS_DCE=1 CYRIUS_MACHO_ARM=1" => "CYRIUS_MACHO_ARM=1" -> "D4 arm64 macOS"
# mutant: intel_mac_plain scripts/build-macos-x86-tarball.sh - "cat cbt/cyrius.cyr | CYRIUS_DCE=1 CYRIUS_MACHO=1" => "cat cbt/cyrius.cyr | CYRIUS_MACHO=1" -> "D4 Intel macOS"
# mutant: setup_plain programs/cyriusly.cyr - "| CYRIUS_DCE=$_d ./build/cycc" => "| ./build/cycc" -> "D5 the compiled setup on Linux x86_64"
# mutant: setup_one_machine programs/cyriusly.cyr - "[ \\\"$(uname -s)\\\" = Linux ]" => "[ \\\"$(uname -s)-$(uname -m)\\\" = Linux-x86_64 ]" -> "D5 the compiled setup on Linux riscv64"
# mutant: twin_plain scripts/cyriusly - "| CYRIUS_DCE=\"$_dce\" ./build/cycc" => "| ./build/cycc" -> "D5 the shell twin on Linux x86_64"
# mutant: twin_one_machine scripts/cyriusly - "[ \"$(uname -s)\" = Linux ]; then _dce=1" => "[ \"$(uname -s)-$(uname -m)\" = Linux-x86_64 ]; then _dce=1" -> "D5 the shell twin on Linux aarch64"
# mutant: driver_plain programs/checks/main.cyr _tool_build "store64(envp, \"CYRIUS_DCE=1\");" => "store64(envp, 0);" -> "D6 "
# mutant: intel_mac_stays src/backend/common/runtime.cyr _dce_compact_why "    var fmt = _emit_fmt(S);" => "    var fmt = _emit_fmt(S);\n    if (fmt == 1) { return \"it waits\"; }" -> "D1 Intel-macOS"
# mutant: words_stay src/backend/common/runtime.cyr _dce_compact_why "    if (_BACKEND_X86_CODE == 0) {\n" => "    if (_BACKEND_X86_CODE == 0) {\n        return \"it waits\";\n" -> "D1 riscv64"
# mutant: addresses_left src/backend/common/dce_words.cyr _dce_word_compact "    _dcw_addrs(S);\n" => "" -> "D2 aarch64"
# (`pulsar` without `_cfg_dce_inject = 1` is red in cbt_self_builds_scrub_env.sh's P3)
set -u
G=cli_ships_dce
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
cd "$ROOT" || exit 2
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "${T:?}"' EXIT
V=$(tr -d '[:space:]' < VERSION)
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
ulimit -c 0 2> /dev/null || true
CANT=""
cannot() { CANT="$CANT${CANT:+; }$1"; echo "  SKIP: $1"; }

# HERE: what D1, D2 and D6 do on this machine. all: x86_64 Linux, every target. own: another machine with a compiler of its
# own, whose programs start here. none: D3, D4 and D5 alone.
HERE=all; OWN=x86_64
if [ "$(uname -s)-$(uname -m)" = Linux-x86_64 ]; then
    [ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
else
    HERE=own; OWN=$(uname -m); rc=0
    { echo 'syscall(60, 42);' | "$CC" > "$T/probe"; } 2> /dev/null || rc=$?
    chmod +x "$T/probe"; [ ! -s "$T/probe" ] || "$T/probe" 2> /dev/null || rc=$?
    [ "$rc" = 42 ] || { HERE=none; cannot "D1, D2 and D6: $CC is no compiler for this machine, $(uname -s) $OWN (name one in CYCC)"; }
fi

u() { od -An -v -tu"$3" -j"$2" -N"$3" "$1" | tr -d ' '; }    # u <file> <offset> <size>
code_elf() { u "$1" $(($(u "$1" 40 8) + 96)) 8; }            # the size of .text, the first section
code_macho() { od -An -v -tu4 -w4 -N4096 "$1" | awk '{ w[NR - 1] = $1 } END { for (i = 8; i < 1000; i++) if (w[i] == 1702125407 && w[i + 1] == 29816) { print w[i + 10]; exit } }'; }
size() { wc -c < "$1" | tr -d ' '; }

# ── D1: the CLI, plain and compacted, for each target ─────────────────────────────────────────────
# cli <tag> <compiler>: $T/<tag>.plain and $T/<tag>.dce, and what the compiler said of each
cli() {
    for _d in 0 1; do
        _o="$T/$1.plain"; [ "$_d" = 0 ] || _o="$T/$1.dce"
        CYRIUS_DCE=$_d "$2" < cbt/cyrius.cyr > "$_o" 2> "$_o.err" && [ -s "$_o" ] \
            || { bad "D1 $1: cbt/cyrius.cyr does not build with CYRIUS_DCE=$_d: $(grep -m1 '^error' "$_o.err" || true)"; return 1; }
        chmod +x "$_o"
    done
}
# shrinks <tag> <elf|macho> [bytes]: the code got shorter by the bytes that the note names; each end is padded to 8. An
# x86_64 Mach-O's __text holds the data too, so the data that the flag drops comes on top there: [bytes] of it at most
shrinks() {
    _p=$("code_$2" "$T/$1.plain"); _c=$("code_$2" "$T/$1.dce")
    _g=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated$/\1/p' "$T/$1.dce.err"); _g=${_g:-0}
    _off=$((${_p:-0} - ${_c:-0} - _g))
    if [ "$_g" -ge 20000 ] && [ "${_c:-0}" -gt 100000 ] && [ "$_off" -ge -8 ] && [ "$_off" -le "${3:-8}" ]; then
        ok "D1 $1: the CLI's code is $_p -> $_c B with CYRIUS_DCE=1 (the file $(size "$T/$1.plain") -> $(size "$T/$1.dce"))"
    else bad "D1 $1: the CLI's code is ${_p:-0} B plain and ${_c:-0} B with CYRIUS_DCE=1, and the note says that $_g went (at least 20,000)"; fi
}
keeps() {   # keeps <tag> <its builder>
    if grep -q 'compaction declined' "$T/$1.dce.err" && [ $(($(size "$T/$1.plain") - $(size "$T/$1.dce"))) -le 4096 ]; then
        ok "D1 $1: the CLI's code stays with CYRIUS_DCE=1 (the file $(size "$T/$1.plain") -> $(size "$T/$1.dce")), so $2 does without it"
    else bad "D1 $1: CYRIUS_DCE=1 makes the CLI shorter now ($(size "$T/$1.plain") -> $(size "$T/$1.dce")): $2, and its row in D4, want the flag"; fi
}
LEGS=""
if [ "$HERE" = own ]; then
    cli "$OWN" "$CC" && { shrinks "$OWN" elf; LEGS=$OWN; }
fi
if [ "$HERE" = all ]; then
    for d0 in $(drv_distinct target); do     # one compiler for each format that the drivers write
        t0=$(drv "$d0" target)
        [ "$t0" != cyx ] || continue         # no CLI is bytecode
        drv_emit "$d0" "$T" || { bad "D1 $t0: $DRV_WHY"; continue; }
        case "$t0" in
            elf-*) cli "${t0#elf-}" "$T/$d0.emit" && { shrinks "${t0#elf-}" elf; LEGS="$LEGS ${t0#elf-}"; } ;;
            macho-aarch64) cli arm64-macOS "$T/$d0.emit" && shrinks arm64-macOS macho ;;
            macho-x86_64) cli Intel-macOS "$T/$d0.emit" && shrinks Intel-macOS macho 2048 ;;
            pe-x86_64) cli Windows "$T/$d0.emit" && keeps Windows scripts/build-windows-tarball.sh ;;
            *) bad "D1 $t0: this gate does not know the format: say in it whether CYRIUS_DCE=1 shrinks its CLI, and in D4 who builds it" ;;
        esac
    done
fi

# ── D2: every verb runs in the compacted bytes ────────────────────────────────────────────────────
VERBS=$(awk '
    /^fn main\(\): i64 \{/ { inmain = 1 }
    inmain && /AUTO_DEPS_VERBS BEGIN/ { skip = 1 }
    inmain && /AUTO_DEPS_VERBS END/   { skip = 0; next }
    inmain && !skip {
        t = $0
        while (match(t, /streq\(cmd, "[^"]*"\)/)) {
            v = substr(t, RSTART, RLENGTH)
            sub(/^streq\(cmd, "/, "", v); sub(/"\)$/, "", v)
            print v
            t = substr(t, RSTART + RLENGTH)
        }
    }
' cbt/cyrius.cyr | LC_ALL=C sort -u)
NV=$(printf '%s\n' "$VERBS" | grep -c . || true)
mask() { sed -E -e 's/[0-9]+(\.[0-9]+)? ?(ms|us|µs|s)\b/N\2/g' -e "s#$D#D#g" "$1"; }
run2() {   # $1 dir, rest = cyrius args: run both CLIs from a fresh copy of $1; 0 when alike
    d=$1; shift
    for c in plain dce; do
        rm -rf "$D/w_$c"; cp -r "$d" "$D/w_$c"
        rc=0; ( cd "$D/w_$c" && CYRIUS_HOME="$D/home" HOME="$D/hh" timeout 120 $EMU "$D/$c" "$@" ) > "$D/o_$c" 2> "$D/e_$c" < /dev/null || rc=$?
        echo "$rc" > "$D/r_$c"
        ( cd "$D/w_$c" && find . -type f | LC_ALL=C sort | xargs -r md5sum ) > "$D/f_$c"
        mask "$D/o_$c" > "$D/o_$c.m"; mask "$D/e_$c" > "$D/e_$c.m"
    done
    cmp -s "$D/o_plain.m" "$D/o_dce.m" && cmp -s "$D/e_plain.m" "$D/e_dce.m" \
        && cmp -s "$D/r_plain" "$D/r_dce" && cmp -s "$D/f_plain" "$D/f_dce"
}
# verbs <target>: its rows, in a directory and a CYRIUS_HOME of its own, since the targets run side by side
verbs() {
    D="$T/verbs_$1"; H="$D/home"; P="$D/proj"; EMU=""
    [ "$1" = "$OWN" ] || EMU="qemu-$1"
    mkdir -p "$H/versions/$V/bin" "$H/versions/$V/lib" "$D/hh" "$D/empty" "$P/src" "$P/tests"
    mv "$T/$1.plain" "$D/plain"; mv "$T/$1.dce" "$D/dce"
    cp -r lib/. "$H/versions/$V/lib/"
    cp "$CC" "$H/versions/$V/bin/cycc"
    printf '%s\n' "$V" > "$H/current"; ln -s "$H/versions/$V/bin" "$H/bin"; ln -s "$H/versions/$V/lib" "$H/lib"
    printf '[package]\nname = "dcep"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["string", "fmt", "alloc"]\n' "$V" > "$P/cyrius.cyml"
    printf 'fn main(): i64 {\n    println("dce probe");\n    return 7;\n}\nvar r = main();\nsyscall(60, r);\n' > "$P/src/main.cyr"
    printf 'include "lib/assert.cyr"\nassert_eq(1 + 1, 2, "sum");\nvar r = assert_summary();\n' > "$P/tests/t.tcyr"
    r0=$GATE_FAILS
    for v in $VERBS; do
        run2 "$D/empty" "$v" --help || bad "D2 $1: cyrius $v --help differs: rc $(cat "$D/r_plain") plain, $(cat "$D/r_dce") compacted, whose first line is '$(head -n 1 "$D/o_dce")'"
    done
    [ "$GATE_FAILS" != "$r0" ] || ok "D2 $1: all $NV derived verbs: --help alike from both CLIs"
    # `deps` from the bare project; the rest from the project it resolved (lib/ + cyrius.lock in place)
    d2=$P; av=""; r0=$GATE_FAILS
    for cmd in "deps" "deps --verify" "build src/main.cyr build/m" "run src/main.cyr" "test tests/t.tcyr"; do
        # shellcheck disable=SC2086
        run2 "$d2" $cmd || bad "D2 $1: cyrius $cmd differs: rc $(cat "$D/r_plain") plain, $(cat "$D/r_dce") compacted; $({ diff "$D/o_plain.m" "$D/o_dce.m" || true; } | head -3 | tr '\n' ' ')"
        case "$cmd" in
            deps) cp -r "$D/w_dce" "$D/proj2"; d2="$D/proj2"
                  [ -f "$D/proj2/cyrius.lock" ] && [ -f "$D/proj2/lib/fmt.cyr" ] || av="$av; deps wrote no lock or no lib/" ;;
            run*) grep -q '^dce probe$' "$D/o_dce" && [ "$(cat "$D/r_dce")" = 7 ] || av="$av; run printed no 'dce probe', or did not exit 7" ;;
            test*) [ "$(cat "$D/r_dce")" = 0 ] && grep -q '1 passed' "$D/o_dce" || av="$av; the test did not pass" ;;
        esac
    done
    [ -z "$av" ] || bad "D2 $1: the probe project did not run through${av}"
    [ "$GATE_FAILS" != "$r0" ] || ok "D2 $1: deps, build, run and test in a project: the same outputs, exit codes and files from both CLIs"
    echo "end"
}
[ -z "$LEGS" ] || [ "$NV" -ge 30 ] || bad "D2 the verb derivation found $NV verbs (floor 30): it is blind"
RAN=""
for leg in $LEGS; do
    [ "$leg" = "$OWN" ] || command -v "qemu-$leg" > /dev/null 2>&1 || { cannot "D2 $leg: qemu-$leg is not installed"; continue; }
    ( ok() { echo "ok $1"; }; bad() { GATE_FAILS=$((GATE_FAILS + 1)); echo "bad $1"; }; verbs "$leg" ) > "$T/$leg.rows" 2>&1 &
    RAN="$RAN $leg:$!"
done
for leg in $RAN; do
    wait "${leg#*:}" || true
    done=0
    while read -r k t; do
        case "$k" in ok) ok "$t" ;; bad) bad "$t" ;; end) done=1 ;; *) echo "  $k $t" ;; esac
    done < "$T/${leg%%:*}.rows"
    [ "$done" = 1 ] || bad "D2 ${leg%%:*}: its rows ended early"
done

# A logging stub compiler: one line per compile, "<first source line> DCE=<value>", then a byte.
mkstub() {   # $1 the stub, $2 the log
    printf '#!/bin/sh\nPATH=/usr/bin:/bin\nl=$(head -n 1)\necho "$l DCE=${CYRIUS_DCE-unset}" >> "%s"\necho x\n' "$2" > "$1"
    chmod +x "$1"
}
seen() { { grep -F "$2 DCE=" "$1" 2> /dev/null || true; } | sed 's/.* DCE=/DCE=/' | sort -u | paste -sd'|' -; }

# ── D3: install.sh ────────────────────────────────────────────────────────────────────────────────
FN=$(sed -n '/^_tool_cc() {$/,/^}$/p' scripts/install.sh)
if [ -z "$FN" ]; then bad "D3 scripts/install.sh has no _tool_cc(): the CLI's builders moved; re-point this row"
else
    X="$T/x3"; mkdir -p "$X/build"; mkstub "$X/build/cycc" "$T/x3.log"
    for c in "cyrius x86_64 linux DCE=1" "cyrius aarch64 linux DCE=1" "cyrius riscv64 linux DCE=1" "cyrius x86_64 macos DCE=unset" \
             "cyrius x86_64 windows DCE=unset" "cyrfmt x86_64 linux DCE=unset" "cyrfmt aarch64 linux DCE=unset"; do
        # shellcheck disable=SC2086
        set -- $c
        : > "$T/x3.log"
        ( cd "$X" && ARCH=$2; OS_SUFFIX=$3; eval "$FN"; echo '# src' | _tool_cc "$1" > /dev/null ) || true
        got=$(seen "$T/x3.log" '# src')
        if [ "$got" = "$4" ]; then ok "D3 _tool_cc $1 on $2 $3: $got"
        else bad "D3 _tool_cc $1 on $2 $3: ${got:-the compiler never ran}, want $4"; fi
    done
fi
for f in _rebuild_stale _build_tool; do
    body=$(awk -v f="$f" '$0 ~ "^    " f "\\(\\) \\{$" { on = 1 } on { print } on && /^    \}$/ { exit }' scripts/install.sh)
    if [ -z "$body" ]; then bad "D3 scripts/install.sh has no $f(): re-point this row"; continue; fi
    if printf '%s\n' "$body" | grep -q '| _tool_cc "$target" >' && ! printf '%s\n' "$body" | grep -q '| \./build/cycc >'; then
        ok "D3 install.sh $f builds through _tool_cc"
    else bad "D3 install.sh $f does not build through _tool_cc (or keeps a bare | ./build/cycc >)"; fi
done

# ── D4: the builders of the archives ──────────────────────────────────────────────────────────────
# Each line that builds the CLI is run as it stands, with the variables it uses, over a stub in each compiler's place.
X="$T/x4"; mkdir -p "$X/build" "$X/cbt" "$X/stage/bin" "$X/w/stage/bin"; echo '# cli' > "$X/cbt/cyrius.cyr"
for s in build/cycc build/cycc_aarch64 w/cc_x w/cc_win; do mkstub "$X/$s" "$T/x4.log"; done
rows=""
for f in .github/workflows/release.yml scripts/build-*-tarball.sh; do
    n=0
    while IFS= read -r l; do
        [ -n "$l" ] || continue
        n=$((n + 1))
        case "$f:$l" in
            *release.yml:*"./build/cycc >"*) what="x86_64 Linux (release.yml)"; want="DCE=1" ;;
            *release.yml:*"./build/cycc_aarch64 >"*) what="aarch64 Linux (release.yml)"; want="DCE=1" ;;
            *build-linux-riscv64-tarball.sh:*) what="riscv64 Linux ($f)"; want="DCE=1" ;;
            *build-macos-arm64-tarball.sh:*) what="arm64 macOS ($f)"; want="DCE=1" ;;
            *build-macos-x86-tarball.sh:*) what="Intel macOS ($f)"; want="DCE=1" ;;
            *build-windows-tarball.sh:*) what="Windows ($f)"; want="DCE=unset" ;;
            *) bad "D4 $f: this gate has no row for the builder '$l': say in it whether D1's flag shrinks that CLI"; continue ;;
        esac
        rows="$rows$what|"
        : > "$T/x4.log"
        ( cd "$X" && WORK=w && STAGE=stage && eval "$l" ) > "$T/x4.out" 2>&1 || true
        got=$(seen "$T/x4.log" '# cli')
        if [ "$got" = "$want" ]; then ok "D4 $what: $got"
        else bad "D4 $what: the CLI is built with ${got:-no compiler: $(head -n 1 "$T/x4.out")}, want $want: $l"; fi
    done <<EOL
$(grep -F 'cbt/cyrius.cyr' "$f" | grep -v '^[[:space:]]*#' | sed 's/^[[:space:]]*//; s/^cyrius) //; s/ ;;$//' || true)
EOL
    [ "$n" -ge 1 ] || bad "D4 $f: no line of it builds cbt/cyrius.cyr: re-point this row"
done
for w in "x86_64 Linux" "aarch64 Linux" "riscv64 Linux" "arm64 macOS" "Intel macOS" "Windows"; do
    case "|$rows" in *"|$w ("*) ;; *) bad "D4 $w: no builder of its archive was found" ;; esac
done

# ── D5: the two setups ────────────────────────────────────────────────────────────────────────────
mkdir -p "$T/un"
printf '#!/bin/sh\ncase "$1" in -s) echo "$FAKE_S" ;; -m) echo "$FAKE_M" ;; *) echo "uname $*" >&2; exit 1 ;; esac\n' > "$T/un/uname"
chmod +x "$T/un/uname"
CMD=$(sed -n 's/^    var build_cmd = "\(.*\)";$/\1/p' programs/cyriusly.cyr | sed 's/\\\(.\)/\1/g')
[ -n "$CMD" ] || bad "D5 programs/cyriusly.cyr has no build_cmd literal: re-point this row"
TW=$(awk '/^        _built=0$/ { on = 1 } on { print } on && /built \$_built tool\(s\)/ { exit }' scripts/cyriusly)
[ -n "$TW" ] || bad "D5 scripts/cyriusly has no setup tool loop: re-point this row"
{ echo '_BINS="cycc cyrius cyrfmt"; _CROSS_BINS=""'; printf '%s\n' "$TW"; } > "$T/twin.sh"; printf '%s\n' "$CMD" > "$T/compiled.sh"
for m in "Linux x86_64 DCE=1" "Linux aarch64 DCE=1" "Linux riscv64 DCE=1" "Darwin arm64 DCE="; do
    # shellcheck disable=SC2086
    set -- $m
    for k in compiled twin; do
        what="the compiled setup"; inherited="CYRIUS_DCE=1"
        # the twin drops an inherited one above its loop (row E4 of bounds_mode_checked.sh)
        [ "$k" = compiled ] || { what="the shell twin"; inherited="CYRIUS_BOUNDS="; }
        S="$T/s_$k"; rm -rf "$S" "$S.log"; mkdir -p "$S/build" "$S/cbt" "$S/programs"; mkstub "$S/build/cycc" "$S.log"
        printf '[release]\nbins = ["cycc", "cyrius", "cyrfmt"]\n' > "$S/cyrius.cyml"
        echo '# cli' > "$S/cbt/cyrius.cyr"; echo '# fmt' > "$S/programs/cyrfmt.cyr"
        ( cd "$S" && env "$inherited" FAKE_S="$1" FAKE_M="$2" PATH="$T/un:$PATH" sh "$T/$k.sh" ) > /dev/null 2>&1 || true
        a=$(seen "$S.log" '# cli'); b=$(seen "$S.log" '# fmt')
        if [ "$a $b" = "$3 DCE=unset" ]; then ok "D5 $what on $1 $2: the CLI is built with CYRIUS_${a}, cyrfmt with none"
        else bad "D5 $what on $1 $2: the CLI '${a:-never built}', cyrfmt '${b:-never built}' (want $3 / DCE=unset)"; fi
    done
done

# ── D6: the check driver ──────────────────────────────────────────────────────────────────────────
if [ "$HERE" != none ]; then
    if "$CC" < programs/checks/main.cyr > "$T/drv" 2> "$T/drv.err" && [ -s "$T/drv" ]; then
        chmod +x "$T/drv"
        R="$T/tree"; mkdir -p "$R/build" "$T/rt" "$T/hh"
        for e in "$ROOT"/* "$ROOT"/.[!.]*; do
            [ -e "$e" ] || continue
            b=$(basename "$e")
            case "$b" in build|.git) continue ;; esac
            ln -s "$e" "$R/$b"
        done
        # a wrapper over the real compiler: it logs the first source line and CYRIUS_DCE (the driver
        # hands its compiles a bare environment, so every path is baked in), then compiles for real
        printf '#!/bin/sh\nPATH=/usr/bin:/bin\nf="%s/in.$$"\ncat > "$f"\necho "$(head -n 1 "$f") DCE=${CYRIUS_DCE-unset}" >> "%s"\n"%s" < "$f"\nr=$?\nrm -f "$f"\nexit $r\n' \
            "$T" "$T/d6.log" "$CC" > "$R/build/cycc"
        chmod +x "$R/build/cycc"
        for t in cyrius cyrfmt; do
            ( cd "$R" && HOME="$T/hh" TMPDIR="$T/rt" timeout 300 "$T/drv" --tool-path "$t" ) > "$T/d6_$t" 2>&1 || true
        done
        a=$(seen "$T/d6.log" '# cyrius — Cyrius Build Tool'); b=$(seen "$T/d6.log" '# cyrfmt — Cyrius code formatter')
        if [ "$a $b" = "DCE=1 DCE=unset" ]; then ok "D6 the check driver builds the CLI with CYRIUS_DCE=1 and cyrfmt with none"
        else bad "D6 the check driver: the CLI compile '${a:-never ran}', cyrfmt '${b:-never ran}' (want DCE=1 / DCE=unset)"; fi
    else bad "D6 the check driver does not compile: $(grep -m1 '^error' "$T/drv.err" || true)"; fi
fi

echo ""
if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
if [ -n "$CANT" ]; then echo "SKIP: $G: $GATE_ROWS rows green; not run: $CANT"; exit 77; fi
echo "PASS: $G ($GATE_ROWS rows: each archive's CLI, and each installer's, is built without the code it never reaches where the flag can take it out, and every verb does the same)"
exit 0
