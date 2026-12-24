# tests/gates/cli_stage.inc — the CLI under test with its compilers beside it, in one directory. A gate that runs
# `cyrius distlib` sources it once ROOT is set:
#
#   . "$ROOT/tests/gates/cli_stage.inc"
#
#   stage_cli <dir> [<file>]   <dir>/cyrius and `stage_compilers <dir>`. The CLI is a copy of <file>; with none, or an
#                              empty word, it is built from cbt/cyrius.cyr
#   stage_compilers <dir>      <dir>/cycc, a copy of the compiler under test, and <dir>/cycc_<x>, which it builds from
#                              src/main_<x>.cyr, for each cross compiler the sidecar verify runs (STAGE_CROSS)
#
#   The compiler under test is $CC, else $CYCC, else build/cycc; a relative path is taken from ROOT.
#
# A file that is missing or empty, or a source that does not build, ends the gate: a `FAIL: <gate>: ` line that names
# it, with the compiler's first error, and exit 1. Never 77: the compiler under test did not do its work.
#
# WHY ONE COPY. The CLI looks for its compilers beside itself, the sidecar verify compiles a bundle for every target,
# and it refuses, by name, when a compiler is missing. 27 gates each built that directory by hand, so a new target's
# compiler was a line to add in all of them. Named .inc, not .sh, as gate.inc is. POSIX sh, safe under `set -eu` and
# `bash -eo pipefail`. Its rows: tests/gates/toolchain/gate_inc_helpers.sh, H8 to H11. CHANGELOG [6.8.2]
STAGE_CROSS="aarch64 riscv64"

_stage_fail() { _st_g=${0##*/}; echo "FAIL: ${_st_g%.sh}: $1"; exit 1; }

# _stage_copy <file> <into> <what it is>
_stage_copy() {
    if [ ! -f "$1" ] || [ ! -x "$1" ]; then _stage_fail "no $3 at $1"; fi
    if [ ! -s "$1" ]; then _stage_fail "the $3 at $1 is EMPTY"; fi
    cp "$1" "$2" || _stage_fail "cannot copy the $3 to $2"
}

# _stage_build <source, from ROOT> <into>. The output is opened before the cd, so <into> may be relative.
_stage_build() {
    if ( cd "$ROOT" && "$_st_cc" < "$1" ) > "$2" 2> "$2.err" && [ -s "$2" ] && chmod +x "$2"; then rm -f "$2.err"; return 0; fi
    _st_e=$(grep -a -m1 error "$2.err" || true)
    _stage_fail "$1 does not build with the compiler under test: ${_st_e:-no error said, and nothing written}"
}

stage_compilers() {
    _st_cc=${CC:-${CYCC:-build/cycc}}
    case $_st_cc in /*) ;; *) _st_cc="$ROOT/$_st_cc" ;; esac
    mkdir -p "$1" || _stage_fail "cannot create $1"
    _stage_copy "$_st_cc" "$1/cycc" "compiler under test"
    for _st_x in $STAGE_CROSS; do _stage_build "src/main_$_st_x.cyr" "$1/cycc_$_st_x"; done
}

stage_cli() {
    stage_compilers "$1"
    if [ -n "${2:-}" ]; then _stage_copy "$2" "$1/cyrius" "CLI"; else _stage_build cbt/cyrius.cyr "$1/cyrius"; fi
}
