#!/bin/sh
# tests/gates/toolchain/check_gate_census.sh — 6.6.8 (bite 8)
#
# EVERY GATE UNDER tests/gates/ IS REGISTERED EXACTLY ONCE, AND EVERY REGISTERED GATE RUNS
# THROUGH THE ONE PATH THAT RECORDS ITS RESULT.
#
# THE DEFECT. 6.6.6 made scripts/check.sh run every shell gate through `_chk_gate` so that a red
# gate is recorded instead of aborting the `set -e` script — and the same release's later lanes
# added TEN gates as bare `sh "$ROOT/tests/gates/…"` lines. check.sh's registry reader
# (`_chk_shell_manifest`) matches only `^_chk_gate`, so for those ten:
#   * a failure ABORTED the run, every `_chk_gate` below it reported NOT RUN, and the FAILED list
#     omitted the culprit;
#   * no selector could reach them: `check.sh frontend` ran 33 of the 39 frontend gates, and
#     codegen / memory / toolchain each skipped some — and every one of those runs could print
#     ALL GREEN;
#   * the driver's registry reader took only `"tests/gates/…"` literals, so the driver row that
#     runs scripts/differential-smoke.sh was unreachable by any selector as well.
# And the tree's only documented orphan check (a grep recipe in programs/checks/main.cyr)
# counted ANY `tests/gates/…` literal as a registration — it read the bare lines as registered
# and reported 0 orphans. A check that shares the defect it checks for reads green.
#
# WHAT IS PINNED — read with `check.sh --registry`, the SAME readers the selectors and the NOT
# RUN bookkeeping use (one line per registration call, duplicates kept):
#   axis 1  every tests/gates/**/*.sh is registered, and registered EXACTLY ONCE
#   axis 2  every registration names a file that exists (tests/gates/… and scripts/…)
#   axis 3  every driver `_gate(` call carries a literal path the reader sees — counted
#           independently from the call sites, so a call with a computed path cannot hide
#   axis 4  scripts/check.sh runs no gate outside `_chk_gate`: a gate path literal appears only
#           on a registration line, and nothing `sh`/`bash`/`.`-runs a $ROOT script except the
#           staging call to scripts/install.sh
#   axis 5  every driver-registered path resolves as a selector (`--resolve gate:<name>`)
#   axis 7  a ratchet: the gates that run the tree's build/cycc without honouring $CYCC (and so
#           cannot be pointed at a candidate compiler through it) do not grow past their ceiling —
#           an assignment, an inline run or staging, or a default through another variable, each
#           reader checked on a fixture per spelling (6.7.17)
#   axis 8  6.7.22 (test-suite pass D): a ratchet on how a gate's own proof is kept — a gate with none
#           (NOPROOF_CEIL), and one whose proof is prose only (PROSE_CEIL), which no run repeats
#   axis 6  ANTI-VACUOUS: the census is run against four mutants of the registry and must go
#           red on each — one `_chk_gate` turned back into a bare `sh` (axes 1 + 4), a gate
#           registered twice (axis 1), a registration of a missing file (axis 2), and a driver
#           `_gate(` whose path is a variable (axis 3).
#
# mutant: assign_blind tests/gates/toolchain/check_gate_census.sh _pinned "if grep -qE \"$HARD_RE\" \"$_pf\"; then" => "if false; then" -> "the ratchet's reader reads `CC="
# mutant: inline_blind tests/gates/toolchain/check_gate_census.sh _pinned "grep -cE \"$INLINE_RE\"" => "grep -cE \"^$\"" -> "the ratchet's reader reads `cat src/main.cyr"
# mutant: default_blind tests/gates/toolchain/check_gate_census.sh _pinned "grep -cE \"$DEFAULT_RE\"" => "grep -cE \"^$\"" -> "the ratchet's reader reads `CC=\"${CC:-"
# mutant: prose_is_proof tests/gates/toolchain/check_gate_census.sh _proofs "else if (com) k = \"prose\"" => "else if (com) k = \"code\"" -> "the proof reader reads case `prose`"
# mutant: letters_only tests/gates/toolchain/check_gate_census.sh _proofs "/(^|[^a-z])muta(nt|t)/" => "/mutant|mutat/" -> "the proof reader reads case `none`"
# mutant: below_header tests/gates/toolchain/check_gate_census.sh _proofs "hdr && " => "" -> "the proof reader reads case `below`"
# mutant: over_ceiling tests/gates/toolchain/check_gate_census.sh _ratchet "-gt \"$2\"" => "-gt 99999" -> "the ceiling check is green"
#
# MUTATION PROOF (6.7.17, axis 7, in a scratch copy of the tree): f1b6f335d's assignment-only reader
# restored -> RED (19 fixture spellings read as 'none'; "95 assign / 0 inline / 0 default — a
# reader is blind"); the cp / ln alternative dropped -> RED on its 2 fixtures; the ${CYCC:-…}
# exclusion dropped -> RED (3 rows); a new gate running `| "$ROOT/build/cycc"`, or one defaulting
# through `${CC:-…}`, -> RED, 151 over the ceiling of 150.
# MUTATION PROOF (6.6.8, outside this gate): with the ten bare `sh` lines restored in
# scripts/check.sh this gate is RED on axes 1 and 4, naming each one (measured with one restored); with
# `_chk_driver_gate_manifest` back to its `"tests/gates/…"`-only grep it is RED on axis 3
# (160 `_gate(` calls, 159 seen — scripts/differential-smoke.sh) and on axis 5.
set -u

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"

# ── THE THREE CEILINGS (axes 7 and 8). Each is what the tree measured; the gate prints the figure, and a
# note when it is lower. Lower them, never raise one: a new gate honours $CYCC and declares its mutant.
CYCC_CEIL=0       # gates that run build/cycc without honouring $CYCC (axis 7)
NOPROOF_CEIL=0    # gates that say nothing of what turns them red (axis 8)
PROSE_CEIL=485    # gates whose proof is prose only (axis 8)

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp -d"; exit 1; }
trap 'rm -rf "$D"' EXIT

FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

# A scratch root carrying only what check.sh's registry readers read (scripts/check.sh and
# programs/checks/*.cyr), plus a stub check binary newer than every source so check.sh never
# rebuilds anything. Nothing here can write the tree or stage a CYRIUS_HOME.
_mkroot() {  # $1 = dir
    mkdir -p "$1/scripts" "$1/build" "$1/programs/checks" "$1/lib" "$1/tmp"
    cp "$ROOT/scripts/check.sh" "$1/scripts/check.sh"
    cp "$ROOT"/programs/checks/*.cyr "$1/programs/checks/"
    cp "$ROOT/VERSION" "$1/"
    : > "$1/lib/placeholder.cyr"
    printf '#!/bin/sh\nexit 0\n' > "$1/build/cycc"
    printf '#!/bin/sh\nexit 0\n' > "$1/build/cyrius_check"
    chmod +x "$1/build/cycc" "$1/build/cyrius_check"
    touch -d '2038-01-01' "$1/build/cyrius_check"
}
_chk() {  # $1 = scratch root; runs its check.sh with the remaining args
    _r=$1; shift
    ( cd "$_r" && env -u CYRIUS_HOME TMPDIR="$_r/tmp" sh scripts/check.sh "$@" )
}

# The census over one scratch root. Prints each finding, returns the number found. Files on
# disk always come from the REAL tree; only the registry (check.sh + the driver sources) varies.
_census() {  # $1 = scratch root, $2 = tag for scratch files
    _R=$1; _t=$2; _n=0
    if ! _chk "$_R" --registry > "$D/$_t.reg" 2>"$D/$_t.err"; then
        echo "    check.sh --registry exited non-zero:"; sed 's/^/      /' "$D/$_t.err"
        return 1
    fi
    find tests/gates -name '*.sh' | LC_ALL=C sort > "$D/$_t.disk"
    grep '^tests/gates/' "$D/$_t.reg" | LC_ALL=C sort > "$D/$_t.regg"
    # axis 1: registered exactly once
    LC_ALL=C comm -23 "$D/$_t.disk" "$D/$_t.regg" | LC_ALL=C sort -u > "$D/$_t.orph"
    while read -r g; do
        [ -n "$g" ] || continue
        echo "    axis 1: NOT REGISTERED (no selector reaches it, a failure is never recorded): $g"
        _n=$((_n + 1))
    done < "$D/$_t.orph"
    LC_ALL=C sort "$D/$_t.reg" | uniq -d > "$D/$_t.dup"
    while read -r g; do
        [ -n "$g" ] || continue
        echo "    axis 1: REGISTERED MORE THAN ONCE (it runs twice): $g"
        _n=$((_n + 1))
    done < "$D/$_t.dup"
    # axis 2: every registration names a real file
    while read -r g; do
        [ -n "$g" ] || continue
        [ -f "$ROOT/$g" ] || { echo "    axis 2: registered but there is NO SUCH FILE: $g"; _n=$((_n + 1)); }
    done < "$D/$_t.reg"
    # axis 3: every driver `_gate(` call is one the reader saw. Call sites counted from the
    # source, independently of the reader's own regex.
    _calls=$(grep -hE '(^|[^A-Za-z0-9_])_gate\(' "$_R"/programs/checks/*.cyr \
        | grep -vE '^[[:space:]]*#' | grep -cvE '^[[:space:]]*fn[[:space:]]+_gate\(' || true)
    _shreg=$(grep -cE '^_chk_gate "\$ROOT/' "$_R/scripts/check.sh" || true)
    _total=$(grep -c . "$D/$_t.reg" || true)
    _drv=$((_total - _shreg))
    if [ "$_calls" != "$_drv" ]; then
        echo "    axis 3: the driver makes $_calls _gate( call(s) but the registry reader sees $_drv — a call whose path is not a literal the reader can see"
        _n=$((_n + 1))
    fi
    # axis 4: no gate runs outside _chk_gate in check.sh
    grep -nE 'tests/gates/[a-z-]+/[A-Za-z0-9_]+\.sh' "$_R/scripts/check.sh" \
        | grep -vE '^[0-9]+:[[:space:]]*#' \
        | grep -vE '^[0-9]+:_chk_gate "\$ROOT/tests/gates/[a-z-]+/[A-Za-z0-9_]+\.sh"([[:space:]].*)?$' > "$D/$_t.bare" || true
    grep -nE '(^|[[:space:];&|(])(sh|bash|\.|exec)[[:space:]]+"?\$\{?ROOT\}?/' "$_R/scripts/check.sh" \
        | grep -vE '^[0-9]+:[[:space:]]*#' \
        | grep -v 'scripts/install\.sh" --refresh-only' >> "$D/$_t.bare" || true
    LC_ALL=C sort -u "$D/$_t.bare" > "$D/$_t.bare2"
    while read -r l; do
        [ -n "$l" ] || continue
        echo "    axis 4: check.sh runs a gate OUTSIDE _chk_gate (a failure aborts the run and no selector sees it): line $l"
        _n=$((_n + 1))
    done < "$D/$_t.bare2"
    return "$_n"
}

R="$D/real"
_mkroot "$R"

echo "axis 1-4: the census over the tree's own registry"
NREG=$(_chk "$R" --registry 2>/dev/null | grep -c . || true)
NDISK=$(find tests/gates -name '*.sh' | grep -c . || true)
# Floors: an empty reader or an empty find would make every axis vacuously green.
[ "$NDISK" -ge 200 ] || _fail "only $NDISK gate file(s) under tests/gates — the find is blind"
[ "$NREG" -ge 200 ] || _fail "check.sh --registry printed only $NREG registration(s) — the reader is blind"
# `|| RC=$?`, never `; RC=$?`: _census RETURNS its finding count as data, and under
# `bash -eo pipefail` a non-zero return on a bare call aborts the gate with no FAIL line (the
# mutants below return >= 2 by design). CHANGELOG [6.6.11]
RC=0
_census "$R" real || RC=$?
[ "$RC" = "0" ] || _fail "the census found $RC problem(s) in the registry (listed above)"
echo "  $NDISK gate file(s), $NREG registration(s)"

echo "axis 5: every driver-registered gate resolves as a selector"
grep -hE '(^|[^A-Za-z0-9_])_gate\(' programs/checks/*.cyr | grep -vE '^[[:space:]]*#' \
    | grep -oE '"(tests/gates|scripts)/[A-Za-z0-9_./-]+\.sh"\);' \
    | sed 's|.*/||; s|\.sh");$||' | LC_ALL=C sort -u > "$D/dnames"
ND=$(grep -c . "$D/dnames" || true)
[ "$ND" -ge 100 ] || _fail "only $ND driver gate name(s) — the driver scan is blind"
sed 's/^/gate:/' "$D/dnames" > "$D/dq"
RC5=0
# shellcheck disable=SC2046  # the selectors are shell words by construction
_chk "$R" --resolve $(cat "$D/dq") > "$D/dres" 2>/dev/null || RC5=$?
[ "$RC5" = "0" ] || { _fail "$(grep -c '^UNRESOLVED' "$D/dres" || true) driver-registered gate(s) do not resolve as a selector"; grep '^UNRESOLVED' "$D/dres" | head -5 | sed 's/^/      /'; }
grep -qx 'gate differential-smoke' "$D/dres" || _fail "the driver's scripts/differential-smoke.sh row is not reachable as gate:differential-smoke"

echo "axis 6: the census goes RED on each mutant (anti-vacuous)"
# 6a: one registered gate turned back into a bare `sh` line — the 6.6.6 shape.
M="$D/m1"; _mkroot "$M"
_victim=$(grep -m1 -E '^_chk_gate "\$ROOT/tests/gates/' "$M/scripts/check.sh" || true)
[ -n "$_victim" ] || _fail "no _chk_gate registration to mutate"
_vpath=$(printf '%s\n' "$_victim" | sed 's|^_chk_gate "\$ROOT/||; s|".*||')
awk -v v="$_victim" '$0 == v && !done { sub(/^_chk_gate /, "sh "); done = 1 } { print }' \
    "$M/scripts/check.sh" > "$M/scripts/check.sh.new" && mv "$M/scripts/check.sh.new" "$M/scripts/check.sh"
RCM=0; _census "$M" m1 > "$D/m1.out" || RCM=$?
[ "$RCM" -ge 2 ] || _fail "a bare \`sh\` gate line was not caught on both axes 1 and 4 (census found $RCM)"
grep -q "axis 1: NOT REGISTERED.*$_vpath" "$D/m1.out" || _fail "mutant 6a: axis 1 did not name $_vpath"
grep -q "axis 4: .*$_vpath" "$D/m1.out" || _fail "mutant 6a: axis 4 did not name the bare line"
# 6b: a gate registered twice.
M="$D/m2"; _mkroot "$M"
printf '_chk_gate "$ROOT/%s"\n' "$_vpath" >> "$M/scripts/check.sh"
RCM=0; _census "$M" m2 > "$D/m2.out" || RCM=$?
grep -q "axis 1: REGISTERED MORE THAN ONCE.*$_vpath" "$D/m2.out" || _fail "mutant 6b: a double registration was not caught (census found $RCM)"
# 6c: a registration of a file that does not exist.
M="$D/m3"; _mkroot "$M"
printf '_chk_gate "$ROOT/tests/gates/toolchain/zz_no_such_gate_census.sh"\n' >> "$M/scripts/check.sh"
RCM=0; _census "$M" m3 > "$D/m3.out" || RCM=$?
grep -q "axis 2: .*zz_no_such_gate_census.sh" "$D/m3.out" || _fail "mutant 6c: a registration with no file was not caught (census found $RCM)"
# 6d: a driver _gate( call whose path the reader cannot see.
M="$D/m4"; _mkroot "$M"
printf 'fn _zz_census_probe(p): i64 {\n    _gate("census probe", p);\n    return 0;\n}\n' >> "$M/programs/checks/main.cyr"
RCM=0; _census "$M" m4 > "$D/m4.out" || RCM=$?
grep -q "axis 3: " "$D/m4.out" || _fail "mutant 6d: a _gate( call with a non-literal path was not caught (census found $RCM)"

echo "axis 7: gates that ignore \$CYCC do not grow (ratchet)"
# A gate that hard-codes `CC="$ROOT/build/cycc"` cannot be pointed at a CANDIDATE compiler
# without overwriting build/cycc; `CC=${CYCC:-"$ROOT/build/cycc"}` can. 6.6.8 converted
# diagnostics/derive_non_struct_rejected.sh (placed from the 6.6.7 reviews) and set this
# ceiling at what remained. LOWER it as gates are converted; never raise it — a new gate
# writes the CYCC form. Derived, printed, and floor-checked so a blind grep cannot pass.
# 6.7.17: the reader reads every way a gate in the tree names the compiler it runs, one reader
# per way, each file counted once under the first that matches:
#   assign   the tree's compiler assigned to any variable, indented or exported —
#            `CC="$ROOT/build/cycc"`, `CC="$R/build/cycc"`, `CC=build/cycc`, and an unconditional
#            `CYCC="$ROOT/build/cycc"` (it overrides the caller's $CYCC);
#   inline   in a gate with no `${CYCC:-…}` form, the tree's compiler run or staged in place:
#            piped into (`| build/cycc`, `| ./build/cycc`, `| "$ROOT/build/cycc"`, env words
#            allowed between), run on a redirected stdin (`"$ROOT/build/cycc" <`, `"$R/build/cycc" <`,
#            `./build/cycc <`), or a `cp` / `ln -s` of it into a staged home or scratch root (what
#            that home's CLI then runs);
#   default  in a gate with no `${CYCC:-…}` form, a default through ANOTHER variable —
#            `${CC:-$ROOT/build/cycc}`, `${CYRIUS_CC:-…}`, `${CYCC_BIN:-…}`: a run with $CYCC set
#            still tests build/cycc there.
# Not counted, by design: a stub written AT a scratch root's build/cycc, a `[ -x … ]` check, text
# inside a fixture, and a release / install script a gate drives (it runs the compiler it names).
# Until 6.7.17 it read only `CC="$ROOT/build/cycc"`: 38 assignment gates, the 33 inline and the 22
# default ones were invisible, and a new gate written any of those ways grew the set unseen. The
# ceiling moved from 63 to what the corrected reader measures — a reader fix, not growth. Each
# spelling is checked below on a fixture of its own, so a narrowed reader goes RED.
# CHANGELOG [6.7.17]
# What moved the ceiling: 6.7.21 139 = 87 assign + 31 inline + 21 default (pass B converted ten); 6.7.20 149;
# 6.7.17 150, the corrected reader's count (63 under the old one). CHANGELOG [6.7.21]
# The tree's compiler as a gate spells it: `build/cycc`, `./build/cycc`, `$ROOT/build/cycc`,
# `$R/build/cycc` (R is the root there), `${ROOT}/…`, `"$ROOT"/…`, quoted or not.
TREE_CC='"?(\$\{?(ROOT|R)\}?"?/|\./)?build/cycc"?'
ENVW='([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*'
HARD_RE='^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*='"$TREE_CC"'[[:space:]]*(#.*)?$'
SOFT_RE='\$\{CYCC:-'
INLINE_RE='(\|[[:space:]]*'"$ENVW$TREE_CC"'([[:space:]]|$))|((^|[[:space:];&|(!])'"$ENVW$TREE_CC"'[[:space:]]*<)|((^|[[:space:];&|(])(cp|ln[[:space:]]+-[a-z]*s[a-z]*)[[:space:]]+"?\$\{?(ROOT|R)\}?"?/build/cycc"?[[:space:]])'
DEFAULT_RE='\$\{[A-Za-z_][A-Za-z0-9_]*:-"?\$\{?(ROOT|R)\}?"?/build/cycc'
# The gates under $1 that run the tree's compiler without honouring $CYCC: `<reader> <file>` each.
_pinned() {
    find "$1" -name '*.sh' | LC_ALL=C sort > "$D/pin.list"
    while read -r _pf; do
        [ -n "$_pf" ] || continue
        if grep -qE "$HARD_RE" "$_pf"; then echo "assign $_pf"; continue; fi
        grep -qE "$SOFT_RE" "$_pf" && continue
        grep -vE '^[[:space:]]*#' "$_pf" > "$D/pin.code" || true
        if [ "$(grep -cE "$INLINE_RE" "$D/pin.code" || true)" -gt 0 ]; then echo "inline $_pf"
        elif [ "$(grep -cE "$DEFAULT_RE" "$D/pin.code" || true)" -gt 0 ]; then echo "default $_pf"; fi
    done < "$D/pin.list"
}
# The reader on a fixture per spelling: `<reader>|<the line>`; `none|…` must not be counted.
FX="$D/pinfx"; mkdir -p "$FX"
# driver-names: lines of made-up gates, one a spelling of the compiler pin
cat > "$D/pin.cases" <<'CASES'
assign|CC="$ROOT/build/cycc"
assign|CC="$R/build/cycc"
assign|CC=build/cycc
assign|CC=$ROOT/build/cycc
assign|CYCC="$ROOT/build/cycc"
assign|    CC="$ROOT/build/cycc"   # indented, with a comment
assign|export CYCC=./build/cycc
assign|COMPILER="$ROOT"/build/cycc
inline|cat src/main.cyr | build/cycc > "$T/o"
inline|cat src/main_cx.cyr | ./build/cycc > "$D/cc" 2>/dev/null; chmod +x "$D/cc"
inline|cat "$T/x.cyr" | CYRIUS_TARGET_AGNOS=1 build/cycc > "$T/x"
inline|CYRIUS_FRAMETRIM=0 sh -c "cat src/main.cyr | build/cycc > \"$TMP/off\""
inline|"$ROOT/build/cycc" < "$T/p.cyr" > "$T/p" 2> "$T/p.err"
inline|if CYRIUS_TARGET_AGNOS=1 "$R/build/cycc" < "$T/p.cyr" > "$T/p.bin"; then :; fi
inline|./build/cycc < src/main_aarch64.cyr > "$D/a" 2>/dev/null || true
inline|( cd "$ROOT" && "$ROOT/build/cycc" < x.cyr > "$T/p" )
inline|if ! "$ROOT/build/cycc" < "$1" > "$2" 2> "$T/build.err"; then exit 1; fi
inline|ln -s "$ROOT/build/cycc" "$R4/build/cycc"
inline|cat "$ROOT/x.cyr" | "$ROOT/build/cycc" > /dev/null
inline|"${ROOT}"/build/cycc < x.cyr > "$T/x"
default|CC="${CC:-$ROOT/build/cycc}"
default|CC=${CYRIUS_CC:-"$ROOT/build/cycc"}
default|CYCC=${CYCC_BIN:-"$ROOT/build/cycc"}
none|CC="${CYCC:-$ROOT/build/cycc}"
none|CC=${CYCC:-"$ROOT/build/cycc"}
none|# cat src/main.cyr | build/cycc > "$T/o"
none|[ -x "$ROOT/build/cycc" ] || { echo "FAIL: build/cycc not built"; exit 1; }
none|printf '#!/bin/sh\nexit 0\n' > "$W/root/build/cycc"
none|cat src/main_aarch64.cyr | ./build/cycc_aarch64 > "$D/x"
none|rm -f "$R/build/cycc-native-aarch64" "$R/build/cycc"
CASES
# Two cases spell a copy from and into build/cycc. Written here with `$''ROOT` so this gate's own source carries no
# backup-then-write-back of the tree's compiler for gates_never_write_tree.sh axis 1 to read (the case files get
# `$ROOT` byte for byte). CHANGELOG [6.7.17]
printf '%s\n' 'inline|cp "$''ROOT/build/cycc" "$T/home/bin/cycc"' 'none|cp "$D/cycc.new" "$''ROOT/build/cycc"' >> "$D/pin.cases"
_ci=0
while IFS='|' read -r _kind _line; do
    _ci=$((_ci + 1))
    printf '%s\n' "$_line" > "$FX/case$_ci.sh"
done < "$D/pin.cases"
# A gate with the ${CYCC:-…} form is not counted for an inline run beside it (it honours $CYCC).
printf '%s\n%s\n' 'CC="${CYCC:-$ROOT/build/cycc}"' 'cat x.cyr | build/cycc > "$T/x"' > "$FX/soft_inline.sh"
_pinned "$FX" > "$D/pin.fx"
_ci=0
while IFS='|' read -r _kind _line; do
    _ci=$((_ci + 1))
    _got=$(grep " $FX/case$_ci.sh\$" "$D/pin.fx" | cut -d' ' -f1 || true)
    [ -n "$_got" ] || _got=none
    [ "$_got" = "$_kind" ] || _fail "the ratchet's reader reads \`$_line\` as '$_got' (want '$_kind')"
done < "$D/pin.cases"
grep -q "soft_inline.sh\$" "$D/pin.fx" && _fail "the ratchet's reader counts a gate with the \${CYCC:-…} form for an inline run beside it"
# The readers' floors are on the fixtures, not on the tree (6.7.22): at a ceiling of 0 the tree has
# nothing for them to find. Every case above was read as its own kind; these say the cases were there.
for _kf in assign:8 inline:13 default:3; do
    _kn=$(grep -c "^${_kf%%:*} $FX/case" "$D/pin.fx" || true)
    [ "$_kn" -ge "${_kf#*:}" ] || _fail "the ratchet's ${_kf%%:*} reader found $_kn fixture(s) (want ${_kf#*:}) — it is blind, or its cases are gone"
done
# _ratchet <count> <ceiling> <what> <the fix> <name of the ceiling>: RED over it, a note under it
_ratchet() {
    if [ "$1" -gt "$2" ]; then _fail "$1 $3 (ceiling $2) — $4"; return 1; fi
    [ "$1" -lt "$2" ] && echo "  note: $1 $3 < ceiling $2 — lower $5 in this gate to $1"
    return 0
}
# ... itself checked at 0, where every ceiling is going: one gate over it is RED, none is not
_rf=$FAILS
_ratchet 1 0 "x" "y" z > /dev/null && { FAILS=$_rf; _fail "the ceiling check is green with 1 over a ceiling of 0"; _rf=$FAILS; }
FAILS=$_rf
_ratchet 0 0 "x" "y" z > "$D/ratchet0" || _fail "the ceiling check is red with 0 at a ceiling of 0"
[ ! -s "$D/ratchet0" ] || _fail "the ceiling check says something with 0 at a ceiling of 0: $(cat "$D/ratchet0")"
_pinned tests/gates > "$D/pin.tree"
NHARD=$(grep -c '^assign ' "$D/pin.tree" || true)
NINL=$(grep -c '^inline ' "$D/pin.tree" || true)
NDEF=$(grep -c '^default ' "$D/pin.tree" || true)
NPIN=$((NHARD + NINL + NDEF))
NSOFT=$(find tests/gates -name '*.sh' -exec grep -lE "$SOFT_RE" {} + | grep -c . || true)
[ "$NSOFT" -ge 10 ] || _fail "only $NSOFT gate(s) honour \$CYCC — the ratchet's reader is blind"
_ratchet "$NPIN" "$CYCC_CEIL" "gates run build/cycc without honouring \$CYCC" "write CC=\${CYCC:-\"\$ROOT/build/cycc\"}" CYCC_CEIL \
    || sed 's/^/      /' "$D/pin.tree" | tail -5
echo "  $NPIN ignore \$CYCC ($NHARD assign, $NINL inline, $NDEF default; ceiling $CYCC_CEIL), $NSOFT honour \$CYCC"

echo "axis 8: a gate's proof re-runs (ratchets on no proof and on prose only)"
# A gate is worth what it catches, and the proof of that is a defect that turns it red. Four ways a gate
# keeps it, read from its text, the first that holds:
#   declared  a `# mutant:` line in the header, its leading comment block — where programs/dev/mutate.cyr
#             reads it; scripts/release-gate.sh step 3c applies every one of them
#   code      the gate plants a mutant itself on every run: the word stands in its code (a `# …` tail aside)
#   prose     the word stands in comments only: a ledger of what was measured once, which nothing repeats
#   none      the word is nowhere
# By text, so `code` is a claim this census does not check: it counts where a proof is kept, not its worth.
# CHANGELOG [6.7.22]
_proofs() {
    find "$1" -name '*.sh' | LC_ALL=C sort | while read -r _pf; do
        awk -v f="$_pf" '
            # the word, not one that holds its letters (commutative, permutation)
            function says(s) { return tolower(s) ~ /(^|[^a-z])muta(nt|t)/ }
            BEGIN { hdr = 1 }
            /^[ \t]*$/ { next }
            !/^#/ { hdr = 0 }
            { w = says($0) }
            w { com = 1 }
            hdr && /^# mutant:/ { decl = 1 }
            w && !/^[ \t]*#/ { c = $0; sub(/[ \t]#.*$/, "", c); if (says(c)) code = 1 }
            END {
                if (decl) k = "declared"
                else if (code) k = "code"
                else if (com) k = "prose"
                else k = "none"
                print k, f
            }' "$_pf"
    done
}
PX="$D/prooffx"; mkdir -p "$PX"
printf '#!/bin/sh\n# what it pins\n# mutant: m1 lib/a.cyr f "1" => "2" -> "row"\nset -u\n' > "$PX/declared.sh"
printf '#!/bin/sh\nset -u\n# mutant: m1 lib/a.cyr f "1" => "2" -> "row"\n' > "$PX/below.sh"
printf '#!/bin/sh\n# what it pins\nsed s/1/2/ "$G" > "$T/mutant.sh"\n' > "$PX/code.sh"
printf '#!/bin/sh\n# MUTATION PROOF: the fix reverted -> RED\necho ok\n' > "$PX/prose.sh"
printf '#!/bin/sh\necho ok   # each mutant was RED once\n' > "$PX/tail.sh"
printf '#!/bin/sh\n# the fix reverted is RED; MUTEX, immutable, commutative and commutant are other words\necho "every permutation"\n' > "$PX/none.sh"
_proofs "$PX" > "$D/proof.fx"
for _pc in declared:declared below:prose code:code prose:prose tail:prose none:none; do
    _got=$(sed -n "s|^\([a-z]*\) $PX/${_pc%%:*}\\.sh\$|\1|p" "$D/proof.fx")
    [ "$_got" = "${_pc#*:}" ] || _fail "the proof reader reads case \`${_pc%%:*}\` as '${_got:-nothing}' (want '${_pc#*:}')"
done
_proofs tests/gates > "$D/proof.tree"
NDECL=$(grep -c '^declared ' "$D/proof.tree" || true)
NCODE=$(grep -c '^code ' "$D/proof.tree" || true)
NPROSE=$(grep -c '^prose ' "$D/proof.tree" || true)
NNONE=$(grep -c '^none ' "$D/proof.tree" || true)
[ $((NDECL + NCODE + NPROSE + NNONE)) = "$NDISK" ] || _fail "the proof reader classed $((NDECL + NCODE + NPROSE + NNONE)) of $NDISK gates"
[ "$NDECL" -ge 30 ] || _fail "only $NDECL gate(s) declare a mutant — the proof reader is blind"
_ratchet "$NNONE" "$NOPROOF_CEIL" "gates say nothing of what turns them red" "declare a \`# mutant:\` line (programs/dev/mutate.cyr)" NOPROOF_CEIL \
    || sed -n 's/^none /      /p' "$D/proof.tree" | tail -5
_ratchet "$NPROSE" "$PROSE_CEIL" "gates keep their proof in prose only" "declare a \`# mutant:\` line (programs/dev/mutate.cyr)" PROSE_CEIL || :
echo "  $NDECL declare a mutant, $NCODE plant their own, $NPROSE in prose only (ceiling $PROSE_CEIL), $NNONE with none (ceiling $NOPROOF_CEIL)"

if [ "$FAILS" -ne 0 ]; then
    echo "check_gate_census: $FAILS FAILURE(S)"
    exit 1
fi
echo "check_gate_census: every gate registered once, every registration runs through _chk_gate or the driver, 4 mutants caught"
exit 0
