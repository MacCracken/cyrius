#!/bin/sh
# install_paths_ship_init_templates.sh — 6.7.7. EVERY install path puts the cyrius-init scaffolding
# templates where the installed cyrius-init binary resolves them: <root>/programs/cyrius-init-templates,
# root = versions/<v> (the binary's own bin/ parent).
#
# ⛔ THE DEFECT. scripts/install.sh has three ways to fill versions/<v>: `--refresh-only` (from a
# checkout — what version-bump.sh and `cyrius pulsar` run), the TARBALL path (`cyriusly install`,
# `curl | sh`), and the SOURCE-BOOTSTRAP path (no tarball for the tag: clone it, bootstrap from the
# seed, build the tools). The first two copied programs/cyrius-init-templates into the slot; the
# source-bootstrap path copied bin/ and lib/ only. After a source install `cyrius init` /
# `cyrius port` ran a binary that could not find a single template.
#
# AXES — install.sh runs under `env -i` with a throwaway HOME, CYRIUS_HOME, TMPDIR and
# XDG_CONFIG_HOME; a stub curl answers 22 to every URL and a stub git "clones" a mini source
# tree, so nothing reaches the network and nothing touches the live store:
#   1  the TARBALL path (CYRIUS_INSTALL_TARBALL, a release-shaped tarball whose
#      programs/cyrius-init-templates is the tree's): the slot's templates equal the tree's
#   2  the REFRESH-ONLY path, from a mini checkout (bins = [], untagged) holding the tree's
#      templates: the slot's templates equal the tree's
#   3  the SOURCE-BOOTSTRAP path (Linux only — install.sh refuses it elsewhere): no tarball, the
#      stub git copies a mini source tree whose bootstrap.sh builds a stub build/cycc; the run must
#      say "bootstrapped from source" (anti-vacuous: it took THAT path) and the slot's templates
#      equal the tree's
#   4  install.ps1 (static — no PowerShell on a check host): it copies <stage>\programs into
#      versions\<v>\programs AND <home>\programs (bin\ is a copy at both levels on Windows)
#   5  scripts/ci.sh (the CI installer — always the x86_64-linux tarball), a stub curl serving a
#      release-shaped tarball + its .sha256: the slot's templates equal the tree's. (Before 6.7.7
#      ci.sh could not install a real tarball at all — tests/gates/toolchain/
#      ci_installs_the_release_tarball.sh.)
#   6  (6.8.2) install.sh ends by listing what it installed: after axis 1's archive and after axis 3's
#      source install every program of the slot's bin/ has its line, a cross compiler marked so. The
#      list was read from ./cyrius.cyml, which is in neither place, and was empty. On a terminal (bash,
#      whose echo does not read escapes, under `script`) no line shows a raw `\033`. And over an arm64
#      macOS archive (a stub uname): cycc_aarch64, that machine's cycc under a second name, has no mark
#   7  (6.8.2) no archive has the dlopen helper (it is C), and a source install has left its clone by the time it is
#      looked for: both said nothing, and lib/fdlopen.cyr and the libssl backend of lib/tls.cyr then failed. On x86_64
#      Linux each prints one line: what is missing, what needs it, the command that builds it, which lib/fdlopen.cyr
#      names too, and which works in this tree. None where a helper is there already, or for arm64 macOS, aarch64 Linux
#      and riscv64 Linux (a stub uname), which have none
# "Equal" is `diff -r` against programs/cyrius-init-templates, whose file count is floored so an
# empty tree cannot read green.
#
# MUTATION LEDGER (6.7.7, measured in this worktree): the source-bootstrap copy removed from
# install.sh (the 6.7.6 shape) -> axis 3 RED ("templates MISSING"), axes 1, 2, 4 green; the
# refresh-only copy removed -> axis 2 RED ("MISSING"); the tarball path's `cp -R` removed -> axis 1
# RED (an empty directory: "differ"); install.ps1's `Copy-Item "$Stage\programs\*"` line removed
# -> axis 4 RED; ci.sh's templates copy removed -> axis 5 RED (and the 6.7.6 ci.sh -> axis 5 RED,
# exit 1 "cycc not found"). Each mutant reddens its own axis alone.
# mutant: list_from_manifest scripts/install.sh - "for bin in \"$CYRIUS_HOME/versions/$VERSION/bin\"/*; do\n    if [ -f \"$bin\" ] && [ -x \"$bin\" ]; then" => "for bin in $(_parse_release_array bins); do\n    if true; then" -> "axis 6 (archive)"
# mutant: cross_unmarked scripts/install.sh - "cycc_*|cycc-native-*)" => "none)" -> "axis 6 (archive)"
# mutant: native_marked scripts/install.sh - "\"cycc_$ARCH\"|\"cycc-native-$ARCH\") ;;" => "none) ;;" -> "axis 6 (arm64 macOS)"
# mutant: raw_escape scripts/install.sh - "printf \"    ${DIM}# create a new project:${RESET}\\n\"" => "echo \"    ${DIM}# create a new project:${RESET}\"" -> "axis 6 (terminal)"
# mutant: helper_unsaid scripts/install.sh - "    warn \"no dlopen-helper here:" => "    : \"no dlopen-helper here:" -> "axis 7 (archive)"
# mutant: helper_everywhere scripts/install.sh - "if [ \"$ARCH\" = x86_64 ] && [ \"$OS_SUFFIX\" = linux ]; then _HAS_DLOPEN_HELPER=1; fi" => "_HAS_DLOPEN_HELPER=1" -> "axis 7 (arm64 macOS)"
# mutant: helper_there scripts/install.sh - "elif [ ! -e \"$CYRIUS_HOME/dlopen-helper\" ]; then" => "else" -> "axis 7 (a helper is there)"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
NAME=install_paths_ship_init_templates
TPL="$ROOT/programs/cyrius-init-templates"

for t in tar gzip diff; do
    command -v "$t" > /dev/null 2>&1 || { echo "SKIP: $NAME — no $t on this host"; exit 77; }
done
NT=$(find "$TPL" -type f 2>/dev/null | grep -c . || true)
[ "$NT" -ge 20 ] || { echo "FAIL: $NAME — only $NT file(s) under programs/cyrius-init-templates; the comparison would be blind"; exit 1; }

W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
fail=0
bad() { echo "  FAIL $1"; sed 's/\x1b\[[0-9;]*m//g' "$W/out" 2>/dev/null | tail -4 | LC_ALL=C tr -c '[:print:]\n' '?' | sed 's/^/    /'; fail=1; }

ARCH=$(uname -m)
case "$ARCH" in x86_64|amd64) ARCH=x86_64 ;; aarch64|arm64) ARCH=aarch64 ;; *) ARCH="" ;; esac
case "$(uname -s | tr '[:upper:]' '[:lower:]')" in linux) OSS=linux ;; darwin) OSS=macos ;; *) OSS="" ;; esac
[ -n "$ARCH" ] && [ -n "$OSS" ] || { echo "SKIP: $NAME — install.sh installs on Linux / macOS x86_64 / aarch64 only"; exit 77; }

# stub curl: nothing is published (so the source path is taken when no local tarball is given, and
# the trailing cyriusly fetch fails quietly). stub git: `git clone … <dest>` copies $W/src.
mkdir -p "$W/fakebin" "$W/gitbin"
printf '#!/bin/sh\nexit 22\n' > "$W/fakebin/curl"
cat > "$W/gitbin/git" <<EOF
#!/bin/sh
[ "\$1" = clone ] || exit 1
for _a in "\$@"; do _d=\$_a; done
mkdir -p "\$_d" && cp -R "$W/src/." "\$_d/"
EOF
chmod +x "$W/fakebin/curl" "$W/gitbin/git"

# inst <cwd> <home> <args...> — install.sh into <home>/store (never <home>/.cyrius: that is the
# user's store by definition, which the refresh-only released-slot guard treats as live). The stub
# git is on PATH only when XPATH names it (axis 3); refresh-only runs the real git.
inst() {
    _d=$1; _h=$2; shift 2
    mkdir -p "$_h/tmp"
    RC=0
    ( cd "$_d" && env -i HOME="$_h" CYRIUS_HOME="$_h/store" PATH="$W/fakebin:${XPATH:+$XPATH:}/usr/bin:/bin" TMPDIR="$_h/tmp" \
        XDG_CONFIG_HOME="$_h/.config" "$@" ) > "$W/out" 2>&1 || RC=$?
}
# shipped <label> <home> — the slot's templates are the tree's, byte for byte
shipped() {
    _st="$2/store/versions/9.9.9/programs/cyrius-init-templates"
    if [ "$RC" -ne 0 ]; then bad "$1: the installer exited $RC"; return 1; fi
    if [ ! -d "$_st" ]; then bad "$1: templates MISSING — versions/9.9.9/programs/cyrius-init-templates was not installed"; return 1; fi
    if ! diff -r "$TPL" "$_st" > "$W/diff" 2>&1; then
        bad "$1: the installed templates differ from programs/cyrius-init-templates"
        head -3 "$W/diff" | sed 's/^/    /'
        return 1
    fi
    return 0
}

# listed <label> <home> [<arch>] — axis 6: the installer's closing list names every program of the slot's bin/
listed() {
    _la=${3:-$ARCH}
    _miss=""; _n=0
    for _f in "$2/store/versions/9.9.9/bin"/*; do
        [ -f "$_f" ] && [ -x "$_f" ] || continue
        _b=${_f##*/}; _n=$((_n + 1)); _x=""
        case "$_b" in "cycc_$_la"|"cycc-native-$_la") ;; cycc_*|cycc-native-*) _x=" (cross-compiler)" ;; esac
        grep -qxF "    + $_b$_x" "$W/out" || _miss="$_miss $_b$_x"
    done
    [ "$_n" -ge 1 ] && [ -z "$_miss" ] && { echo "  ok axis 6 ($1): the closing list names the $_n installed program(s)"; return 0; }
    bad "axis 6 ($1): $_n program(s) installed, not in the closing list:$_miss"
}

# helper <label> <lines wanted> — axis 7: the run said that the dlopen helper is missing, or did not
HCMD='cc -O2 -fPIE -pie -o ~/.cyrius/dlopen-helper programs/dlopen-helper.c -ldl'
HLINE="no dlopen-helper here: lib/fdlopen.cyr, and the libssl backend of lib/tls.cyr, do not work without it. To build it, in a cyrius checkout: $HCMD"
helper() {
    _hn=$(grep -c dlopen-helper "$W/out" || true); _he=$(grep -cF -- "$HLINE" "$W/out" || true)
    [ "$RC" -eq 0 ] && [ "$_hn $_he" = "$2 $2" ] && { echo "  ok axis 7 ($1): $2 line(s) on the missing dlopen helper"; return 0; }
    bad "axis 7 ($1): exit $RC, $_hn line(s) that name the dlopen helper, $_he of them the one (want $2)"
}
HWANT=0
[ "$ARCH" != x86_64 ] || [ "$OSS" != linux ] || HWANT=1

# ── axis 1 (+6): the tarball path ──
S1="$W/t1/stage/cyrius-9.9.9-$ARCH-$OSS"
mkdir -p "$S1/bin" "$S1/lib" "$S1/programs" "$W/t1/cwd"
printf '#!/bin/sh\necho stub-cycc\n' > "$S1/bin/cycc"
chmod +x "$S1/bin/cycc"
cp "$S1/bin/cycc" "$S1/bin/cycc_riscv64"
printf 'fn x(): i64 { return 0; }\n' > "$S1/lib/x.cyr"
cp -R "$TPL" "$S1/programs/"
( cd "$W/t1/stage" && tar czf "$W/t1/tb.tar.gz" "cyrius-9.9.9-$ARCH-$OSS" ) || { echo "FAIL: $NAME — cannot build the axis-1 tarball"; exit 1; }
inst "$W/t1/cwd" "$W/h1" CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/t1/tb.tar.gz" sh "$ROOT/scripts/install.sh"
shipped "axis 1 (tarball path)" "$W/h1" && echo "  ok axis 1: the tarball path ships the templates ($NT files) to versions/<v>/programs"
listed archive "$W/h1"
helper archive "$HWANT"
mkdir -p "$W/h8/store"; printf '#!/bin/sh\n' > "$W/h8/store/dlopen-helper"
inst "$W/t1/cwd" "$W/h8" CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/t1/tb.tar.gz" sh "$ROOT/scripts/install.sh"
helper "a helper is there" 0
# an arm64 macOS archive, installed under a stub uname: cycc and cycc_aarch64 are one file (scripts/build-macos-arm64-tarball.sh)
mkdir -p "$W/unamebin" "$W/t1/arm"
printf '#!/bin/sh\ncase "${1:-}" in -m) echo arm64 ;; *) echo Darwin ;; esac\n' > "$W/unamebin/uname"; chmod +x "$W/unamebin/uname"
cp -R "$S1" "$W/t1/arm/cyrius-9.9.9-aarch64-macos"
rm -f "$W/t1/arm/cyrius-9.9.9-aarch64-macos/bin/cycc_riscv64"
for b in cycc_aarch64 cycc_cx; do cp "$S1/bin/cycc" "$W/t1/arm/cyrius-9.9.9-aarch64-macos/bin/$b"; done
( cd "$W/t1/arm" && tar czf "$W/t1/arm.tar.gz" cyrius-9.9.9-aarch64-macos ) || { echo "FAIL: $NAME — cannot build the arm64 macOS tarball"; exit 1; }
XPATH="$W/unamebin" inst "$W/t1/cwd" "$W/h7" CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/t1/arm.tar.gz" sh "$ROOT/scripts/install.sh"
listed "arm64 macOS" "$W/h7" aarch64
helper "arm64 macOS" 0
mkdir -p "$W/unamebin2" "$W/t1/a64"
printf '#!/bin/sh\ncase "${1:-}" in -m) echo aarch64 ;; *) echo Linux ;; esac\n' > "$W/unamebin2/uname"; chmod +x "$W/unamebin2/uname"
cp -R "$S1" "$W/t1/a64/cyrius-9.9.9-aarch64-linux"
( cd "$W/t1/a64" && tar czf "$W/t1/a64.tar.gz" cyrius-9.9.9-aarch64-linux ) || { echo "FAIL: $NAME — cannot build the aarch64 Linux tarball"; exit 1; }
XPATH="$W/unamebin2" inst "$W/t1/cwd" "$W/h9" CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/t1/a64.tar.gz" sh "$ROOT/scripts/install.sh"
helper "aarch64 Linux" 0
# and riscv64 Linux (6.8.4): the slot has the templates, the list its programs, and no line on the helper
mkdir -p "$W/unamebin3" "$W/t1/rv"
printf '#!/bin/sh\ncase "${1:-}" in -m) echo riscv64 ;; *) echo Linux ;; esac\n' > "$W/unamebin3/uname"; chmod +x "$W/unamebin3/uname"
cp -R "$S1" "$W/t1/rv/cyrius-9.9.9-riscv64-linux"
rm -f "$W/t1/rv/cyrius-9.9.9-riscv64-linux/bin/cycc_riscv64"; cp "$S1/bin/cycc" "$W/t1/rv/cyrius-9.9.9-riscv64-linux/bin/cycc_cx"
( cd "$W/t1/rv" && tar czf "$W/t1/rv.tar.gz" cyrius-9.9.9-riscv64-linux ) || { echo "FAIL: $NAME — cannot build the riscv64 Linux tarball"; exit 1; }
XPATH="$W/unamebin3" inst "$W/t1/cwd" "$W/h11" CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/t1/rv.tar.gz" sh "$ROOT/scripts/install.sh"
shipped "axis 1 (riscv64 Linux)" "$W/h11" && echo "  ok axis 1 (riscv64 Linux): the templates are in versions/<v>/programs"
listed "riscv64 Linux" "$W/h11" riscv64
helper "riscv64 Linux" 0
if command -v script > /dev/null 2>&1 && command -v bash > /dev/null 2>&1 && [ "$OSS" = linux ]; then
    inst "$W/t1/cwd" "$W/h6" CYRIUS_VERSION=9.9.9 CYRIUS_INSTALL_TARBALL="$W/t1/tb.tar.gz" TERM=xterm \
        script -qec "bash '$ROOT/scripts/install.sh'" /dev/null
    if [ "$RC" -eq 0 ] && LC_ALL=C grep -q "$(printf '\033')" "$W/out" && ! grep -qF '\033' "$W/out"; then
        echo "  ok axis 6 (terminal): the closing text has colours and no raw escape"
    else bad "axis 6 (terminal): exit $RC, raw escapes on $(grep -cF '\033' "$W/out") line(s)"; fi
else
    echo "  SKIP: axis 6 (terminal): no \`script\` (util-linux) or no bash on this host"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

# ── axis 2: the refresh-only path, from a mini checkout ──
M="$W/m2"
mkdir -p "$M/lib" "$M/scripts" "$M/programs"
cp "$ROOT/scripts/install.sh" "$M/scripts/install.sh"
printf '9.9.9\n' > "$M/VERSION"
printf 'fn x(): i64 { return 0; }\n' > "$M/lib/x.cyr"
printf '[package]\nname = "m"\nversion = "9.9.9"\n\n[release]\nbins = []\ncross_bins = []\nscripts = []\n' > "$M/cyrius.cyml"
cp -R "$TPL" "$M/programs/"
if command -v git > /dev/null 2>&1; then
    ( cd "$M" && git init -q && git config user.email t@t && git config user.name t && git add -A && git commit -qm m ) > /dev/null 2>&1
fi
inst "$M" "$W/h2" sh scripts/install.sh --refresh-only
shipped "axis 2 (refresh-only path)" "$W/h2" && echo "  ok axis 2: the refresh-only path ships the templates to versions/<v>/programs"

# ── axis 3: the source-bootstrap path ──
if [ "$OSS" = linux ]; then
    # The mini source tree the stub git "clones". bootstrap.sh builds a build/cycc that copies
    # stdin to stdout, and src/main.cyr is a script that does the same, so install.sh's self-host
    # check (cycc(src) run on src, cmp) holds without a real compiler.
    mkdir -p "$W/src/bootstrap" "$W/src/src" "$W/src/lib" "$W/src/programs" "$W/c3"
    printf 'mkdir -p build && printf "#!/bin/sh\\ncat\\n" > build/cycc && chmod +x build/cycc\n' > "$W/src/bootstrap/bootstrap.sh"
    printf '#!/bin/sh\ncat\n' > "$W/src/src/main.cyr"
    printf 'fn x(): i64 { return 0; }\n' > "$W/src/lib/x.cyr"
    printf '[package]\nname = "cyrius"\nversion = "9.9.9"\n\n[release]\nbins = ["cycc"]\ncross_bins = []\nscripts = []\n' > "$W/src/cyrius.cyml"
    cp -R "$TPL" "$W/src/programs/"
    XPATH="$W/gitbin" inst "$W/c3" "$W/h3" CYRIUS_VERSION=9.9.9 sh "$ROOT/scripts/install.sh"
    if ! grep -q "bootstrapped from source" "$W/out"; then
        bad "axis 3 (source-bootstrap path): the run never reached the source bootstrap (exit $RC)"
    else
        shipped "axis 3 (source-bootstrap path)" "$W/h3" && echo "  ok axis 3: the source-bootstrap path ships the templates to versions/<v>/programs"
        listed "source install" "$W/h3"
        helper "source install" "$HWANT"
    fi
else
    echo "  SKIP: axis 3: install.sh's source bootstrap is Linux-only (it refuses on $OSS)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

# ── axis 7, the command itself ──
grep -qF "$HCMD" "$ROOT/lib/fdlopen.cyr" && echo "  ok axis 7 (lib/fdlopen.cyr): FDL_ERR_HELPER_MISSING names the same command" \
    || bad "axis 7 (lib/fdlopen.cyr): FDL_ERR_HELPER_MISSING does not name the command install.sh prints"
if [ "$HWANT" = 0 ] || ! command -v cc > /dev/null 2>&1; then
    echo "  SKIP: axis 7 (the command): not an x86_64 Linux host with a C compiler"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    mkdir -p "$W/h10/.cyrius" "$W/co/programs"; cp "$ROOT/programs/dlopen-helper.c" "$W/co/programs/"
    rc=0; ( cd "$W/co" && HOME="$W/h10" sh -c "$HCMD" ) > "$W/out" 2>&1 || rc=$?
    [ "$rc" = 0 ] && [ -x "$W/h10/.cyrius/dlopen-helper" ] && echo "  ok axis 7 (the command): it builds ~/.cyrius/dlopen-helper" \
        || bad "axis 7 (the command): exit $rc, ~/.cyrius/dlopen-helper $([ -e "$W/h10/.cyrius/dlopen-helper" ] && echo there || echo absent)"
fi

# ── axis 4: install.ps1 (static) ──
PS="$ROOT/scripts/install.ps1"
a4=0
: > "$W/out"
grep -qF 'Copy-Item "$Stage\programs\*" "$VerDir\programs\" -Force -Recurse' "$PS" || { bad "axis 4: install.ps1 no longer copies <stage>\\programs into versions\\<v>\\programs"; a4=1; }
grep -qF 'Copy-Item "$VerDir\programs\*" "$CyriusHome\programs\" -Force -Recurse' "$PS" || { bad "axis 4: install.ps1 no longer copies the templates beside <home>\\bin"; a4=1; }
[ "$a4" -eq 0 ] && echo "  ok axis 4: install.ps1 copies the templates into versions\\<v>\\programs and <home>\\programs"

# ── axis 5: scripts/ci.sh ──
if command -v sha256sum > /dev/null 2>&1; then
    T5="$W/t5"; S5="$T5/stage/cyrius-9.9.9-x86_64-linux"; TB5="cyrius-9.9.9-x86_64-linux.tar.gz"
    mkdir -p "$S5/bin" "$S5/lib" "$S5/programs" "$T5/rel" "$T5/cibin" "$T5/cwd" "$W/h5/tmp"
    printf '#!/bin/sh\necho stub\n' > "$S5/bin/cycc"
    cp "$S5/bin/cycc" "$S5/bin/cyrius"
    chmod +x "$S5/bin/cycc" "$S5/bin/cyrius"
    printf 'fn x(): i64 { return 0; }\n' > "$S5/lib/x.cyr"
    cp -R "$TPL" "$S5/programs/"
    { ( cd "$T5/stage" && tar czf "$T5/rel/$TB5" "cyrius-9.9.9-x86_64-linux" ) && ( cd "$T5/rel" && sha256sum "$TB5" > "$TB5.sha256" ); } \
        || { echo "FAIL: $NAME — cannot build the axis-5 tarball"; exit 1; }
    cat > "$T5/cibin/curl" <<EOF
#!/bin/sh
out=""; url=""
while [ \$# -gt 0 ]; do case "\$1" in -o) out=\$2; shift 2 ;; -*) shift ;; *) url=\$1; shift ;; esac; done
f="$T5/rel/\${url##*/}"
[ -f "\$f" ] || exit 22
if [ -n "\$out" ]; then cp "\$f" "\$out"; else cat "\$f"; fi
EOF
    chmod +x "$T5/cibin/curl"
    RC=0
    ( cd "$T5/cwd" && env -i HOME="$W/h5" CYRIUS_HOME="$W/h5/store" PATH="$T5/cibin:/usr/bin:/bin" TMPDIR="$W/h5/tmp" \
        sh "$ROOT/scripts/ci.sh" 9.9.9 ) > "$W/out" 2>&1 || RC=$?
    shipped "axis 5 (ci.sh)" "$W/h5" && echo "  ok axis 5: scripts/ci.sh ships the templates to versions/<v>/programs"
else
    echo "  SKIP: axis 5: no sha256sum (ci.sh verifies the tarball with it or shasum)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

if [ "$fail" -eq 0 ] && [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
[ "$fail" -eq 0 ] || { echo "FAIL: $NAME"; exit 1; }
echo "PASS: $NAME (the tarball, refresh-only and source-bootstrap paths of install.sh, install.ps1 and scripts/ci.sh ship programs/cyrius-init-templates; install.sh lists what it installed, and says that there is no dlopen helper)"
