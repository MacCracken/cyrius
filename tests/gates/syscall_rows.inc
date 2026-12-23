# tests/gates/syscall_rows.inc — the ONE reader of src/backend/common/syscall_rows.cyr for the gates. Source it once
# ROOT is set:
#
#   . "$ROOT/tests/gates/syscall_rows.inc"
#
#   sysx_rows <aarch64|riscv64> [FILE]
#       print one line per row that architecture takes, in the table's order:  <src> <dst> <shape> <call> <native call>
#       (the two names are the trailing comment's: "rename -> renameat    (aarch64)" gives `rename renameat`, "read" gives
#       `read read`). FILE defaults to the tree's table. Fails (1), saying why on stderr and printing nothing, when the file is missing, when a line that
#       calls SYSX_ROW is not spelled the one way below (a row the reader would drop is a row no gate looks at), or
#       when fewer than 75 rows come out: 90 % of the 83 aarch64 and 84 riscv64 rows of 6.8.1. A caller writes
#       `sysx_rows aarch64 > "$D/rows" || exit 1`.
#
# WHY ONE COPY. Ten gates each decoded `cmp x8,#src` / `movz x8,#dst` words out of ESYSXLAT's source text with a mask
# of their own; three of those masks had once admitted other registers' words. The rows are written as rows now, and
# WHICH rows a backend takes is its own SYSX_ROW's first lines: tests/gates/platform/esysxlat_row_order.sh holds this
# file's answer for aarch64 to the chain the compiler really emits, tests/gates/platform/riscv64_syscall_routes.sh the
# one for riscv64 to the calls its program really makes. The generator reads the table itself
# (programs/gen_syscall_xlat.cyr). CHANGELOG [6.8.1]
sysx_rows() {
    _sr_f=${2:-"$ROOT/src/backend/common/syscall_rows.cyr"}
    case "$1" in
        aarch64) _sr_not='SXR_RENAME_AT2|SXR_RENAMEAT2' ;;
        riscv64) _sr_not='SXR_RENAME_AT' ;;
        *) echo "FAIL: sysx_rows: no rows are known for the architecture '$1'" >&2; return 1 ;;
    esac
    [ -f "$_sr_f" ] || { echo "FAIL: sysx_rows: $_sr_f is missing" >&2; return 1; }
    _sr_out=$(awk -v no="^($_sr_not)\$" '
        /^[ \t]*#/ { next }
        !/SYSX_ROW[ \t]*\(/ { next }
        !/^    SYSX_ROW\(S, [0-9]+, [0-9]+, SXR_[A-Z0-9_]+\); +# [a-z0-9_]+/ {
            printf "FAIL: sysx_rows: line %d is not `SYSX_ROW(S, <src>, <dst>, SXR_<shape>);  # <name>`: %s\n", FNR, $0 > "/dev/stderr"
            bad = 1; next
        }
        {
            s = $0; sub(/^ *SYSX_ROW\(S, /, "", s); gsub(/[,();]/, " ", s); split(s, p, " ")
            if (p[3] ~ no) next
            c = $0; sub(/^[^#]*# /, "", c); t = c; sub(/[^a-z0-9_].*$/, "", c)
            if (t ~ /^[a-z0-9_]+ -> [a-z0-9_]+/) { sub(/^[a-z0-9_]+ -> /, "", t); sub(/[^a-z0-9_].*$/, "", t) } else t = c
            print p[1], p[2], p[3], c, t; n++
        }
        END { if (bad) exit 1
              if (n < 75) { printf "FAIL: sysx_rows: only %d rows read (floor 75)\n", n > "/dev/stderr"; exit 1 } }' "$_sr_f") || return 1
    printf '%s\n' "$_sr_out"
}
