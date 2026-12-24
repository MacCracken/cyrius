#!/bin/sh
# tests/gates/toolchain/gate_inc_helpers.sh — 6.7.22 (test-suite pass F)
#
# THE HELPERS EVERY GATE MAY SOURCE (tests/gates/gate.inc) DO WHAT THEY SAY.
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
#   H7  _pid_runs: yes for a process that runs; no for one that has ended and is not collected yet (its
#       parent never waits), for a pid no process has, and for none
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/gate_inc_helpers.sh`):
# mutant: no_kill tests/gates/gate.inc _wine_down "    WINEPREFIX=\"$1\" wineserver -k >/dev/null 2>&1 || true\n" => "" -> "H2 "
# mutant: ambient_prefix tests/gates/gate.inc _wine_down "WINEPREFIX=\"$1\" wineserver -k" => "wineserver -k" -> "H2 "
# mutant: no_rmdir tests/gates/gate.inc _wine_down "rm -rf \"$_ws\" || true" => ":" -> "H3 "
# mutant: rm_all tests/gates/gate.inc _wine_down "rm -rf \"$_ws\" || true" => "rm -rf /tmp/.wine-\"$(id -u)\"/server-*-\"${_ws##*-}\" \"${_ws%-*}\"-* || true" -> "H3 "
# mutant: no_guard tests/gates/gate.inc _wine_down "    [ -d \"${1:-}\" ] || return 0\n" => "" -> "H4 "
# mutant: count tests/gates/gate.inc - "bad() { GATE_FAILS=$((GATE_FAILS + 1)); " => "bad() { " -> "H1 "
# mutant: zombie_runs tests/gates/gate.inc _pid_runs "\"\"|Z*)" => "\"\")" -> "H7 "
# It runs no cyrius compiler. CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
NAME=gate_inc_helpers
INC="$ROOT/tests/gates/gate.inc"
[ -f "$INC" ] || { echo "FAIL: $NAME: $INC is missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# This gate's own rows and teardown are written out: they must not be what is under test.
SRV=""
_down() {
    if [ -n "$SRV" ] && kill -0 "$SRV" 2>/dev/null; then WINEPREFIX="$D/real" wineserver -k > /dev/null 2>&1; fi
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
else echo "  SKIP: H5 (no bash on this host)"; fi

if command -v wineserver > /dev/null 2>&1; then
    mkdir "$D/real"
    # A server dir is named from the prefix's inode, and a killed run leaves its own behind: at a reused inode its old
    # socket read as "started", the teardown ran before the server did, and the row was red now and then under load.
    RS=$(sdir "$D/real"); rm -rf "$RS"
    WINEPREFIX="$D/real" HOME="$D" XDG_CACHE_HOME="$D/.cache" wineserver -f -p > /dev/null 2>&1 &
    SRV=$!
    n=0; while [ ! -S "$(sdir "$D/real")/socket" ] && [ "$n" -lt 100 ] && kill -0 "$SRV" 2>/dev/null; do sleep 0.1; n=$((n + 1)); done
    if [ -S "$(sdir "$D/real")/socket" ]; then
        printf '. "$INC"\n_wine_down "$D/real"\n' > "$D/t.sh"
        rc=0; INC="$INC" D="$D" timeout 60 sh -eu "$D/t.sh" > "$D/out" 2>&1 || rc=$?
        if [ "$rc" = 0 ] && ! kill -0 "$SRV" 2>/dev/null && [ ! -d "$(sdir "$D/real")" ]; then _ok "H6 a real wineserver on a private prefix is gone, its server dir with it"
        else _fail "H6 a real wineserver: rc $rc, the server $(kill -0 "$SRV" 2>/dev/null && echo alive || echo gone), its dir $([ -d "$(sdir "$D/real")" ] && echo left || echo gone)"; fi
    else echo "  SKIP: H6 (wineserver did not start on a private prefix here)"; fi
else echo "  SKIP: H6 (no wineserver on this host)"; fi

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

if [ "$FAILS" = 0 ]; then echo "PASS: $NAME"; exit 0; fi
echo "FAIL: $NAME ($FAILS)"
exit 1
