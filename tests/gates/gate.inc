# tests/gates/gate.inc — the helpers a gate sources, once ROOT is set:
#
#   . "$ROOT/tests/gates/gate.inc"
#
#   ok <row>               print `  ok: <row>`, count it in GATE_ROWS
#   bad <row>              print `  FAIL: <row>`, count it in GATE_FAILS
#   _wine_down <prefix>    stop the wineserver of the wine prefix <prefix> (a directory) and remove
#                          its server dir: every gate that runs wine calls it from its EXIT trap,
#                              trap '_wine_down "$WP"; rm -rf "$T"' EXIT
#                          and before it deletes a prefix itself. A prefix wine never made is a no-op.
#   _pid_runs <pid>        rc 0 while the process runs, 1 once it has ended. A process that has ended and that
#                          no parent has collected (state Z) does not run: `ps -p` and `kill -0` still find
#                          it, for ever where pid 1 collects no orphan, as in many containers. CHANGELOG [6.8.2]
#
# WHY ONE COPY. 138 gates carried `_wine_down` as text of their own, in five spellings, and each new
# wine gate copied a sixth. Axis 9 of tests/gates/toolchain/gates_never_write_tree.sh reads a gate's
# teardown THROUGH this file (the call's argument in place of $1), so a change here is judged for
# every gate that sources it; its axis 10 keeps new copies out.
#
# Named .inc, not .sh: it is no gate, and every reader of tests/gates/**/*.sh (the registry census,
# the counts, the corpus floors) takes a .sh there for one. A gate whose rows are printed in another
# format keeps its own `ok` / `bad`, defined after this line. Its own gate:
# tests/gates/toolchain/gate_inc_helpers.sh. CHANGELOG [6.7.22]
GATE_ROWS=0
GATE_FAILS=0
ok() { GATE_ROWS=$((GATE_ROWS + 1)); echo "  ok: $1"; }
bad() { GATE_FAILS=$((GATE_FAILS + 1)); echo "  FAIL: $1"; }

_pid_runs() {
    case "$(ps -o stat= -p "${1:-0}" 2>/dev/null | tr -d ' ')" in ""|Z*) return 1 ;; esac
    return 0
}

# `wineserver -k` leaves the prefix's server dir, /tmp/.wine-<uid>/server-<dev>-<ino>, behind: it is
# named from the prefix directory's own device and inode, so it is read before anything deletes that.
_wine_down() {
    [ -d "${1:-}" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$1" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$1" 2>/dev/null || echo 0)")"
    WINEPREFIX="$1" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$1" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
