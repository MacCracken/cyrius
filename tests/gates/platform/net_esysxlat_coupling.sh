#!/bin/sh
# net_esysxlat_coupling.sh — v6.5.11
#
# `lib/net.cyr` issues x86_64 socket syscall NUMBERS on every target and relies on the
# compiler's ESYSXLAT table to renumber them. That is the SANCTIONED pattern, not a defect:
# CLAUDE.md — "aarch64 stdlib syscall numbers that collide with an x86 number in ESYSXLAT get
# silently mis-remapped — use the x86 number + an ESYSXLAT entry."
#
# ⛔ WHAT THIS GATE EXISTS FOR. The coupling is INVISIBLE to both sides. `net.cyr` cannot state
# that it depends on those rows, and `emit.cyr` cannot state that something depends on them. Delete
# a row, or add a target whose table lacks them, and the entire INET surface breaks with NO signal
# until someone runs a socket program on that hardware. That is exactly how v6.2.10 happened: the
# renumbers existed ONLY in the _TARGET_MACHO==2 branch, so on native aarch64-Linux every net.cyr
# call hit the wrong syscall (socket 41 -> pivot_root -> -EPERM, fcntl 72 -> pselect6, poll 7 ->
# fsetxattr) and it went unseen because cycc's own self-host never opens a socket.
#
# This asserts the coupling STRUCTURALLY, which is the only way available: a behavioural test
# passes on x86 whether or not the aarch64 rows exist, so the host suite can never catch this.
# The premise-check for issue 2026-07-30-net-cyr-x86-only-socket-syscall-numbers concluded that
# the numbers themselves are correct as-is (verified on real pi: net_v6_connect + socket_syscalls
# both rc=0) and that the missing piece was this gate, not a per-arch rewrite.
#
# 6.7.22 - it read the rows' trailing COMMENTS ("# connect     42→203"), so a row renumbering to the wrong
# call, its comment intact, was green; and only the numbers net.cyr NAMES, not the ones it issues raw
# (connect 42, getsockopt 55), so getsockopt's row could go. Both arms' rows are read as the numbers they
# compare and move now, against what the kernel tables (tests/data/syscalls) and the x86 Mach-O backend's
# own row say the call is. CHANGELOG [6.7.22]
# 6.8.1 - the Linux rows are rows of a table two backends share (src/backend/common/syscall_rows.cyr), so axis 1 asks
# it for aarch64 and for riscv64, each against its own kernel table.
#
# MUTATION (programs/dev/mutate.cyr runs these): a Linux row moving another call's number; the row of a raw
# literal gone; a Mach-O row moving another call's number; net.cyr respelled in aarch64 numbers.
# mutant: linux_wrong_number src/backend/common/syscall_rows.cyr SYSX_ROWS "SYSX_ROW(S, 42, 203, SXR_RENUM);" => "SYSX_ROW(S, 42, 202, SXR_RENUM);" -> "x86 #42 connect -> 203 on aarch64 Linux"
# mutant: raw_literal_row_gone src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 55, 209, SXR_RENUM);          # getsockopt\n" => "" -> "x86 #55 getsockopt -> 209 on aarch64 Linux"
# mutant: macho_wrong_number src/backend/aarch64/emit.cyr ESYSXLAT "_esx_arm(S, 42, 98);" => "_esx_arm(S, 42, 97);" -> "x86 #42 connect -> Darwin 98 in the Mach-O arm"
# mutant: native_number lib/net.cyr - "var NSYS_SOCKET = 41;" => "var NSYS_SOCKET = 198;" -> "net.cyr does NOT carry the native aarch64 socket number"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"

pass=0; fail=0
check() {
    if [ "$2" = "$3" ]; then
        printf '  ok: %s (%s)\n' "$1" "$3"; pass=$((pass + 1))
    else
        printf '  FAIL: %s (got %s, want %s)\n' "$1" "$3" "$2"; fail=$((fail + 1))
    fi
}

NET=lib/net.cyr
EMIT=src/backend/aarch64/emit.cyr
X86=src/backend/x86/emit.cyr
KX=tests/data/syscalls/x86_64.tbl
. "$ROOT/tests/gates/syscall_rows.inc"

# ESYSXLAT's Mach-O arm, comments and blanks off: the `_TARGET_MACHO == 2` branch, up to its own
# `return 0;`. Anchored on the FUNCTION: the same test opens other fns' branches. The Linux rows: the
# shared table, as each architecture takes it.
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: net_esysxlat_coupling: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
for a in aarch64 riscv64; do sysx_rows $a > "$D/$a" 2>&1 || { sed 's/^/  /' "$D/$a"; exit 1; }; done
awk -v M="$D/macho" '/^fn ESYSXLAT\(S\): i64 \{/ { f = 1; next }
    !f { next }
    /^}/ { exit }
    f == 1 && /if \(_TARGET_MACHO == 2\) \{/ { f = 2; next }
    { t = $0; sub(/#.*/, "", t); gsub(/[ \t]/, "", t) }
    f == 2 && /^        return 0;/ { exit }
    f == 2 { print t > M }' "$EMIT"
[ -s "$D/macho" ] || { echo "  FAIL: could not read ESYSXLAT's Mach-O arm out of $EMIT"; exit 1; }
awk '/^fn EMACHO_SYSXLAT\(S\): i64 \{/ { f = 1 } f && /^}/ { exit } f { sub(/#.*/, ""); gsub(/[ \t]/, ""); print }' "$X86" > "$D/x86"

# The x86 numbers net.cyr issues: the ones it names and the ones it spells raw. Parsed from source, so a
# NEW one is covered the moment it is written. (From 0xF000 = 61440 up it is a PE reroute, no syscall.)
sed 's/#.*//' "$NET" > "$D/net"
{ grep -E '^var (N?SYS_[A-Z0-9_]+) = [0-9]+;' "$D/net" | grep -oE '= [0-9]+' | grep -oE '[0-9]+'
  grep -oE 'syscall\([0-9]+ *[,)]' "$D/net" | grep -oE '[0-9]+'; } | awk '$1 < 4096' | sort -un > "$D/nums"
NUMS=$(cat "$D/nums")
echo "the x86 numbers $NET issues: $(echo $NUMS)"
check "the scan read them, named (41) and raw (55) (floor 8)" yes \
    "$([ "$(wc -l < "$D/nums")" -ge 8 ] && grep -qx 41 "$D/nums" && grep -qx 55 "$D/nums" && echo yes || echo no)"

# Two arms, two axes: the v6.2.10 defect WAS "a row, in the Mach-O arm only".
echo "axis 1 — every one is renumbered to the same call on each Linux architecture that needs it:"
for a in aarch64 riscv64; do
    for n in $NUMS; do
        name=$(awk -v n="$n" '$1 == n { print $2; exit }' "$KX")
        # poll and epoll_wait have no number of their own there: the call that replaced them
        case "$name" in poll) to=ppoll ;; epoll_wait) to=epoll_pwait ;; *) to=$name ;; esac
        dst=$(awk -v c="$to" '$2 == c { print $1; exit }' "tests/data/syscalls/$a.tbl")
        [ -n "$name" ] && [ -n "$dst" ] || { check "x86 #$n has a call of one name in both kernel tables ($a)" yes no; continue; }
        check "x86 #$n $name -> $dst on $a Linux: the rows for $n" "$dst" \
            "$(awk -v n="$n" '$1 == n { print $2 }' "$D/$a" | paste -sd' ' -)"
    done
done

echo "axis 2 — and in the Mach-O arm, to the number the x86 Mach-O backend gives that call:"
for n in $NUMS; do
    name=$(awk -v n="$n" '$1 == n { print $2; exit }' "$KX")
    hex=$(sed -n "s/^_msx(S,$n,0x2\([0-9A-F]\{6\}\));.*/\1/p" "$D/x86" | head -1)
    [ -n "$hex" ] || { check "x86 #$n $name has a row in EMACHO_SYSXLAT" yes no; continue; }
    dst=$((0x$hex))
    check "x86 #$n $name -> Darwin $dst in the Mach-O arm: the row, and rows for $n" "1 1" \
        "$(grep -cF "_esx_arm(S,$n,$dst);" "$D/macho" || true) $(grep -cF "_esx_arm(S,$n," "$D/macho" || true)"
done

echo "axis 3 — net.cyr still uses x86 numbers (the sanctioned pattern), not native aarch64 ones:"
# If someone "fixes" net.cyr to carry native aarch64 numbers, the rows above stop
# matching and the surface silently breaks on the OTHER targets. 198 is aarch64 socket.
native=$(grep -cE '^var N?SYS_SOCKET = 198;' "$NET" || true)
check "net.cyr does NOT carry the native aarch64 socket number" 0 "$native"
x86=$(grep -cE '^var NSYS_SOCKET = 41;' "$NET" || true)
check "net.cyr carries the x86 socket number" 1 "$x86"

echo ""
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
echo "PASS: net.cyr <-> ESYSXLAT socket coupling is intact on aarch64 and riscv64 Linux and on arm64 macOS"
