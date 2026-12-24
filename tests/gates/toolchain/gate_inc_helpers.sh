#!/bin/sh
# tests/gates/toolchain/gate_inc_helpers.sh — 6.7.22 (test-suite pass F)
#
# THE HELPERS EVERY GATE MAY SOURCE (tests/gates/gate.inc) DO WHAT THEY SAY, and so do the two that put the CLI and its
# compilers into a directory (tests/gates/cli_stage.inc).
#
# WHY. `_wine_down` was 138 copies of one function. One copy is one place to fix it, and one place to
# break every wine gate at once: a teardown that no longer stops the server is silent (it runs in an EXIT
# trap, its output thrown away) and leaves a wineserver and a /tmp/.wine-<uid> directory per gate per run.
# gates_never_write_tree.sh axis 9 reads its text; this gate runs it.
#
# ROWS (each in a fresh shell that sources the file, as a gate does)
#   H1  ok / bad: the two line formats, and the two counters
#   H2  _wine_down stops the server of the prefix it is HANDED — `wineserver -k`, then `-w`, each with
#       WINEPREFIX that directory, whatever WINEPREFIX the gate exported (a wineserver stand-in on PATH
#       logs its calls)
#   H3  it removes that prefix's server dir, and not another prefix's
#   H4  a prefix that was never made, and no prefix at all: nothing runs, rc 0 (`set -eu` too)
#   H5  from an EXIT trap under `bash -eo pipefail`, its own failing steps do not change the gate's verdict
#   H6  a real wineserver, started on a private prefix: gone afterwards, its server dir with it (SKIP by
#       name without wine)
#   H6b this gate's own teardown stops its server when the server's dir is gone already. No `# mutant:` line: the
#       mutant (`wineserver -k` in _stop) leaves a server behind each time. By hand 2026-12-24: RED, the server alive
#   H7  _pid_runs: yes for a process that runs; no for one that has ended and is not collected yet (its
#       parent never waits), for a pid no process has, and for none
#   cli_stage.inc, on a made-up root with stand-in sources and compilers:
#   H8  stage_cli: the CLI, cycc and every cross compiler, each executable and each from its own source; the CLI built
#       with no file given, a copy of the one given
#   H9  a relative $CYCC is taken from ROOT, whatever directory the gate is in; $CC comes before it
#   H10 a source that does not build, or that a compiler leaves empty at rc 0, ends the gate: `FAIL: <gate>: `, the
#       source, the compiler's error, exit 1
#   H11 no compiler, no CLI, an empty CLI: the same, by name
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/gate_inc_helpers.sh`):
# mutant: no_kill tests/gates/gate.inc _wine_down "    WINEPREFIX=\"$1\" wineserver -k >/dev/null 2>&1 || true\n" => "" -> "H2 "
# mutant: ambient_prefix tests/gates/gate.inc _wine_down "WINEPREFIX=\"$1\" wineserver -k" => "wineserver -k" -> "H2 "
# mutant: no_rmdir tests/gates/gate.inc _wine_down "rm -rf \"$_ws\" || true" => ":" -> "H3 "
# mutant: rm_all tests/gates/gate.inc _wine_down "rm -rf \"$_ws\" || true" => "rm -rf /tmp/.wine-\"$(id -u)\"/server-*-\"${_ws##*-}\" \"${_ws%-*}\"-* || true" -> "H3 "
# mutant: no_guard tests/gates/gate.inc _wine_down "    [ -d \"${1:-}\" ] || return 0\n" => "" -> "H4 "
# mutant: count tests/gates/gate.inc - "bad() { GATE_FAILS=$((GATE_FAILS + 1)); " => "bad() { " -> "H1 "
# mutant: zombie_runs tests/gates/gate.inc _pid_runs "\"\"|Z*)" => "\"\")" -> "H7 "
# mutant: one_cross_only tests/gates/cli_stage.inc - "STAGE_CROSS=\"aarch64 riscv64\"" => "STAGE_CROSS=\"aarch64\"" -> "H8 "
# mutant: given_cli_ignored tests/gates/cli_stage.inc stage_cli "if [ -n \"${2:-}\" ]; then" => "if false; then" -> "H8 "
# mutant: relative_to_cwd tests/gates/cli_stage.inc stage_compilers "*) _st_cc=\"$ROOT/$_st_cc\" ;;" => "" -> "H9 "
# mutant: empty_is_built tests/gates/cli_stage.inc _stage_build " && [ -s \"$2\" ]" => "" -> "H10 "
# mutant: unbuilt_goes_on tests/gates/cli_stage.inc _stage_build "    _stage_fail \"$1 does not build" => "    echo \"$1 does not build" -> "H10 "
# mutant: empty_cli_taken tests/gates/cli_stage.inc _stage_copy "    if [ ! -s \"$1\" ]; then _stage_fail \"the $3 at $1 is EMPTY\"; fi\n" => "" -> "H11 "
# It runs no cyrius compiler. CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
NAME=gate_inc_helpers
INC="$ROOT/tests/gates/gate.inc"
[ -f "$INC" ] || { echo "FAIL: $NAME: $INC is missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# This gate's own rows and teardown are written out: they must not be what is under test.
# The next line stands once in this file: the mutant new_copy of gates_never_write_tree.sh is anchored on it.
SRV=""
# By its pid: `wineserver -k` finds a server through its directory, and the _wine_down under test may have removed that
# and left the server. Each run of this gate's mutants left three so. CHANGELOG [6.8.2]
_stop() {
    if [ -n "$SRV" ] && kill "$SRV" 2>/dev/null; then wait "$SRV" 2>/dev/null || true; fi
    SRV=
}
_down() {
    _stop
    for _p in "$D/wp" "$D/other" "$D/real"; do [ -d "$_p" ] && rm -rf "$(sdir "$_p")"; done
    rm -rf "$D"
}
trap _down EXIT
FAILS=0
_ok() { echo "  ok: $1"; }
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
# The server dir wine names for prefix $1.
sdir() { echo "/tmp/.wine-$(id -u)/server-$(stat -c %D "$1")-$(printf %x "$(stat -c %i "$1")")"; }
mkdir "$D/bin" "$D/wp" "$D/other"
printf '#!/bin/sh\necho "$* [$WINEPREFIX]" >> "%s/calls"\nexit 1\n' "$D" > "$D/bin/wineserver"; chmod +x "$D/bin/wineserver"
# t SHELL-WORDS... — the script on stdin, run with the stand-in first on PATH; its output in $D/out.
t() { rm -f "$D/calls"; rc=0; PATH="$D/bin:$PATH" INC="$INC" D="$D" "$@" "$D/t.sh" > "$D/out" 2>&1 || rc=$?; }

cat > "$D/t.sh" <<'X'
. "$INC"
ok "one"; ok "two"; bad "three"
echo "$GATE_ROWS $GATE_FAILS"
X
t sh -eu
[ "$rc" = 0 ] && [ "$(cat "$D/out")" = "  ok: one
  ok: two
  FAIL: three
2 1" ] && _ok "H1 ok and bad print their lines and count (2 rows, 1 failure)" || _fail "H1 ok / bad: rc $rc, $(tr '\n' '|' < "$D/out")"

(umask 077; mkdir -p "$(sdir "$D/wp")" "$(sdir "$D/other")")
cat > "$D/t.sh" <<'X'
. "$INC"
WINEPREFIX="$D/other"; export WINEPREFIX
_wine_down "$D/wp"
X
t sh -eu
[ "$rc" = 0 ] && [ "$(cat "$D/calls" 2>/dev/null)" = "-k [$D/wp]
-w [$D/wp]" ] && _ok "H2 wineserver -k then -w, on the prefix it is handed (another one exported)" \
    || _fail "H2 the wineserver calls: rc $rc, '$(tr '\n' '|' < "$D/calls" 2>/dev/null)'"
if [ ! -d "$(sdir "$D/wp")" ] && [ -d "$(sdir "$D/other")" ]; then _ok "H3 that prefix's server dir is removed, another prefix's is not"
else _fail "H3 the server dirs: the handed prefix's $([ -d "$(sdir "$D/wp")" ] && echo left || echo gone), the other's $([ -d "$(sdir "$D/other")" ] && echo left || echo GONE)"; fi

cat > "$D/t.sh" <<'X'
. "$INC"
_wine_down "$D/never_made"
_wine_down
echo reached
X
t sh -eu
[ "$rc" = 0 ] && [ "$(cat "$D/out")" = reached ] && [ ! -e "$D/calls" ] && _ok "H4 a prefix never made, and no prefix: nothing runs, rc 0" \
    || _fail "H4 a prefix never made / no prefix: rc $rc, out '$(tr '\n' '|' < "$D/out")', calls '$(tr '\n' '|' < "$D/calls" 2>/dev/null)'"

if command -v bash > /dev/null 2>&1; then
    cat > "$D/t.sh" <<'X'
. "$INC"
trap '_wine_down "$D/wp"' EXIT
exit 0
X
    t bash -eo pipefail
    [ "$rc" = 0 ] && [ "$(grep -c . "$D/calls" 2>/dev/null)" = 2 ] && _ok "H5 an EXIT trap under bash -eo pipefail: a failing wineserver leaves the verdict 0" \
        || _fail "H5 the trap under bash -eo pipefail: rc $rc, calls '$(tr '\n' '|' < "$D/calls" 2>/dev/null)'"
else echo "  SKIP: H5 (no bash on this host)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi

if command -v wineserver > /dev/null 2>&1; then
    mkdir "$D/real"
    _start() {
        # A server dir is named from the prefix's inode, and a killed run leaves its own behind: at a reused inode its old
        # socket read as "started", the teardown ran before the server did, and the row was red now and then under load.
        RS=$(sdir "$D/real"); rm -rf "$RS"
        WINEPREFIX="$D/real" HOME="$D" XDG_CACHE_HOME="$D/.cache" wineserver -f -p > /dev/null 2>&1 &
        SRV=$!
        n=0; while [ ! -S "$RS/socket" ] && [ "$n" -lt 100 ] && kill -0 "$SRV" 2>/dev/null; do sleep 0.1; n=$((n + 1)); done
        [ -S "$RS/socket" ]
    }
    if _start; then
        printf '. "$INC"\n_wine_down "$D/real"\n' > "$D/t.sh"
        rc=0; INC="$INC" D="$D" timeout 60 sh -eu "$D/t.sh" > "$D/out" 2>&1 || rc=$?
        if [ "$rc" = 0 ] && ! kill -0 "$SRV" 2>/dev/null && [ ! -d "$(sdir "$D/real")" ]; then
            SRV=   # ended and collected: its pid may be another process by now, and _stop must not signal that
            _ok "H6 a real wineserver on a private prefix is gone, its server dir with it"
        else _fail "H6 a real wineserver: rc $rc, the server $(kill -0 "$SRV" 2>/dev/null && echo alive || echo gone), its dir $([ -d "$(sdir "$D/real")" ] && echo left || echo gone)"; fi
        _stop
        if _start; then
            rm -rf "$RS"; P=$SRV; _stop
            if kill -0 "$P" 2>/dev/null; then _fail "H6b this gate's teardown left its server (pid $P): the server's dir was gone"
            else _ok "H6b this gate's teardown stops its server with the server's dir gone"; fi
        else _fail "H6b the second wineserver did not start on the prefix the first one had"; fi
    else echo "  SKIP: H6 (wineserver did not start on a private prefix here)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
else echo "  SKIP: H6 (no wineserver on this host)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi

# The shell starts a child and becomes `sleep`, which never collects it.
sh -c 'sleep 0 & echo $! > "$1"; exec sleep 60' sh "$D/z.pid" &
P=$!
n=0; while [ ! -s "$D/z.pid" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
Z=$(cat "$D/z.pid" 2>/dev/null)
n=0; while [ "$n" -lt 100 ]; do case "$(ps -o stat= -p "${Z:-0}" 2>/dev/null)" in *Z*) break ;; esac; sleep 0.1; n=$((n + 1)); done
printf '. "$INC"\nfor p in %s %s 4194305; do _pid_runs $p && echo yes || echo no; done\n_pid_runs && echo yes || echo no\n' "$P" "$Z" > "$D/t.sh"
t sh -eu
[ "$rc" = 0 ] && [ "$n" -lt 100 ] && [ "$(tr '\n' ' ' < "$D/out")" = "yes no no no " ] && _ok "H7 _pid_runs: a running process yes; one ended and not collected, a pid of none, and no pid no" \
    || _fail "H7 _pid_runs: rc $rc, '$(tr '\n' ' ' < "$D/out")' (want 'yes no no no'; an uncollected child $([ "$n" -lt 100 ] && echo made || echo 'NOT made'))"
kill -9 "$P" 2>/dev/null || true; wait "$P" 2>/dev/null || true   # its status is the KILL, 137

# ── cli_stage.inc. A stand-in compiler writes `<its own name>: <the source it read>`.
SINC="$ROOT/tests/gates/cli_stage.inc"
R="$D/root"
mkdir -p "$R/src" "$R/cbt" "$R/cc" "$D/else"
echo a64-source > "$R/src/main_aarch64.cyr"; echo rv-source > "$R/src/main_riscv64.cyr"; echo cli-source > "$R/cbt/cyrius.cyr"
for c in cc1 cc2; do printf '#!/bin/sh\nprintf "%s: "; cat\n' "$c" > "$R/cc/$c"; done
printf '#!/bin/sh\nread -r l\n[ "$l" = rv-source ] || { echo "$l"; exit 0; }\necho "error:src/main_riscv64.cyr:7: a planted error" >&2\nexit 1\n' > "$R/cc/refuses"
printf '#!/bin/sh\nread -r l\n[ "$l" = rv-source ] || echo "$l"\n' > "$R/cc/empties"
printf 'my-cli\n' > "$R/mycli"; : > "$R/nocli"
chmod +x "$R/cc/"* "$R/mycli" "$R/nocli"
# st <$CC> <$CYCC> <stage_cli's words>: from another directory, as a gate called zz_gate.sh; what it staged in $D/got
st() {
    rm -rf "$D/st"; _a=$1; _b=$2; shift 2
    printf 'set -eu\n. "$SINC"\nstage_cli "$@"\necho reached\n' > "$D/zz_gate.sh"
    rc=0; ( cd "$D/else" && env -u CC -u CYCC ROOT="$R" SINC="$SINC" ${_a:+"CC=$_a"} ${_b:+"CYCC=$_b"} sh "$D/zz_gate.sh" "$@" ) > "$D/out" 2>&1 || rc=$?
    : > "$D/got"
    for f in "$D/st"/*; do [ -x "$f" ] && printf '%s=%s ' "${f##*/}" "$(sed -n '$p' "$f")" >> "$D/got"; done
    return 0
}
CROSS="cycc_aarch64=cc1: a64-source cycc_riscv64=cc1: rv-source"
st "$R/cc/cc1" "" "$D/st"
a="$rc $(cat "$D/out") $(cat "$D/got")"
st "$R/cc/cc1" "" "$D/st" "$R/mycli"
b="$rc $(cat "$D/out") $(cat "$D/got")"
CYCC1='cycc=printf "cc1: "; cat'
if [ "$a" = "0 reached $CYCC1 $CROSS cyrius=cc1: cli-source " ] && [ "$b" = "0 reached $CYCC1 $CROSS cyrius=my-cli " ]; then
    _ok "H8 stage_cli: the CLI (built, or a copy of the one given), cycc and the cross compilers, each from its own source"
else _fail "H8 stage_cli: with no CLI given '$a', with one '$b'"; fi
st "" cc/cc2 "$D/st"
a="$rc $(cat "$D/got")"
st cc/cc1 cc/cc2 "$D/st"
b="$rc $(cat "$D/got")"
if [ "$a" = "0 $(echo "$CYCC1 $CROSS cyrius=cc1: cli-source " | sed 's/cc1/cc2/g')" ] && [ "$b" = "0 $CYCC1 $CROSS cyrius=cc1: cli-source " ]; then
    _ok "H9 a relative \$CYCC is taken from ROOT, and \$CC comes before it"
else _fail "H9 a relative compiler: \$CYCC alone '$a', \$CC beside it '$b'"; fi
W="FAIL: zz_gate: src/main_riscv64.cyr does not build with the compiler under test: "
st "$R/cc/refuses" "" "$D/st"
a="$rc $(cat "$D/out")"
st "$R/cc/empties" "" "$D/st"
b="$rc $(cat "$D/out")"
if [ "$a" = "1 ${W}error:src/main_riscv64.cyr:7: a planted error" ] && [ "$b" = "1 ${W}no error said, and nothing written" ]; then
    _ok "H10 a cross compiler that does not build, or is written empty at rc 0: the gate ends, naming it"
else _fail "H10 a compiler that does not build: '$a'; written empty: '$b'"; fi
st "$R/cc/none" "" "$D/st"
a="$rc $(cat "$D/out")"
st "$R/cc/cc1" "" "$D/st" "$R/none"
b="$rc $(cat "$D/out")"
st "$R/cc/cc1" "" "$D/st" "$R/nocli"
c="$rc $(cat "$D/out")"
if [ "$a" = "1 FAIL: zz_gate: no compiler under test at $R/cc/none" ] && [ "$b" = "1 FAIL: zz_gate: no CLI at $R/none" ] \
    && [ "$c" = "1 FAIL: zz_gate: the CLI at $R/nocli is EMPTY" ]; then _ok "H11 no compiler, no CLI, an empty CLI: each named, exit 1"
else _fail "H11 what is not there: '$a'; '$b'; '$c'"; fi

if [ "$FAILS" != 0 ]; then echo "FAIL: $NAME ($FAILS)"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME"
