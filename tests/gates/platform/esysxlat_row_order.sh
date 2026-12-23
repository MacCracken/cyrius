#!/bin/sh
# esysxlat_row_order.sh — v6.6.5. No ESYSXLAT row RE-CAPTURES an earlier row's product.
#
# ⛔ THE CLASS, WHICH HAS SHIPPED FOUR TIMES. `ESYSXLAT`'s ELF-aarch64 arm emits the rows of
# src/backend/common/syscall_rows.cyr as a SEQUENTIAL `cmp x8,#src / b.ne / movz x8,#dst` chain
# with no early exit: once a row rewrites x8, every row BELOW it still compares against the
# NEW value. So a row whose SOURCE equals an earlier row's PRODUCT silently re-rewrites a
# call that was already correct:
#   v6.2.x  flock 73→32 had to be placed ABOVE poll 7→73, or every ppoll became flock;
#   v6.4.42 epoll_wait 232→22 had to go BELOW pipe 22→59, or every epoll became pipe2;
#   v6.1.3  newfstatat 262→79 / utimensat 280→88 had to go BELOW getcwd 79→17 / symlink
#           88→36, or the at-family was re-caught;
#   v6.5.36 ppoll/signalfd4 hit it from the other side, and kybernet's ENTIRE aarch64
#           target was non-functional for two releases because of it.
# Every one of those was found by a human reading the chain, or by a consumer. Each fix
# wrote the ordering rule into a COMMENT next to its own row. A comment is not a check.
#
# ⭐ WHAT THIS ASSERTS IS THE PROPERTY, NOT A ROW LIST. Take the rows as (src, dst) pairs in
# table order (tests/gates/syscall_rows.inc) and fail if any later row's src equals any earlier row's dst.
# That is the whole invariant, it needs no maintenance when a row is added, and it is the
# thing the four comments above are each a special case of. v6.6.5 added fourteen rows whose
# order is load-bearing in three separate places at once (nanosleep 35→101 before the
# unlinkat rows that produce 35; ftruncate 77→46 after sendmsg 46→211; truncate 76→45 after
# recvfrom 45→207), which is what made a structural check worth writing.
#
# ⚠ SCOPE: the ELF arm ONLY. The `_TARGET_MACHO == 2` branch cannot have this bug at all —
# it compares x8 and writes x16, two different registers — so including it would produce
# false positives (e.g. rt_sigaction 134→46 "produces" 46, which is a Darwin number).
#
# THE TABLE IS THE CHAIN (6.8.1). The rows used to be read out of the emitter's hex words; they are rows of a table
# now, so the last axis compiles one variable-number call with the aarch64 compiler built from this tree, decodes the
# shared stub it carries, and requires those rows, in that order, to be the table's: a row this gate judges and the
# backend does not emit, or the reverse, fails by name.
#
# riscv64 (6.8.1) leaves its search at the first row that matches, so no order can hurt it; what CAN is two rows with
# one source, of which only the first ever runs. That is checked for both architectures.
#
# Anti-vacuous: the reader's own floor, and the positive controls below.
#
# MUTATIONS (programs/dev/mutate.cyr runs these):
# mutant: mkdir_below_fdatasync src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 75, 83, SXR_RENUM);           # fdatasync\n" => "    SYSX_ROW(S, 75, 83, SXR_RENUM);           # fdatasync\n    SYSX_ROW(S, 83, 34, SXR_RENUM);           # mkdir\n" -> "re-capture(s) in ESYSXLAT's ELF-aarch64 chain"
# mutant: unlinkat_above_nanosleep src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 35, 101, SXR_RENUM);          # nanosleep\n" => "    SYSX_ROW(S, 263, 35, SXR_RENUM);          # unlinkat\n    SYSX_ROW(S, 35, 101, SXR_RENUM);          # nanosleep\n" -> "re-capture(s) in ESYSXLAT's ELF-aarch64 chain"
# mutant: band_above_a_compat_row src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 9, 222, SXR_RENUM);           # mmap\n" => "    SYSX_ROW(S, 1288, 288, SXR_RENUM);        # pkey_mprotect\n    SYSX_ROW(S, 9, 222, SXR_RENUM);           # mmap\n" -> "an alias-band row"
# mutant: statx_row_gone src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 1291, 291, SXR_RENUM);        # statx\n" => "" -> "alias(es) with no renumber row"
# mutant: two_rows_one_source src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 1291, 291, SXR_RENUM);        # statx\n" => "    SYSX_ROW(S, 1291, 291, SXR_RENUM);        # statx\n    SYSX_ROW(S, 1291, 290, SXR_RENUM);        # statx\n" -> "source(s) with two rows"
# mutant: row_not_emitted src/backend/aarch64/emit.cyr SYSX_ROW "    if (shape == SXR_RENAMEAT2) { return 0; }" => "    if (shape == SXR_RENAMEAT2 || shape == SXR_DUP3) { return 0; }" -> "the chain the compiler emits is not the table"
# mutant: wrong_destination src/backend/aarch64/emit.cyr SYSX_ROW "(dst << 5)" => "((dst | 1) << 5)" -> "the chain the compiler emits is not the table"
# mutant: reformatted_row src/backend/common/syscall_rows.cyr SYSX_ROWS "SYSX_ROW(S, 3, 57, SXR_RENUM);" => "SYSX_ROW(S, 3, 57, 0);" -> "sysx_rows: line"
# Swapping sendmsg 46→211 and ftruncate 77→46 fails this gate and, run under qemu-aarch64, 12 assertions of
# tests/tcyr/crossos/syscall_shm_fd_passing.tcyr (every ftruncate returns -EFAULT, because 46 is sendmsg).
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
. "$ROOT/tests/gates/syscall_rows.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: esysxlat_row_order: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: esysxlat_row_order: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT

# ── the rows ────────────────────────────────────────────────────────────────────────
# stderr into the log: the reader names the line it could not read
sysx_rows aarch64 > "$D/a64" 2>&1 || { cat "$D/a64"; exit 1; }
sysx_rows riscv64 > "$D/rv64" 2>&1 || { cat "$D/rv64"; exit 1; }
ROWS=$(awk '{ print $1, $2 }' "$D/a64")

nrows=$(printf '%s\n' "$ROWS" | grep -c '^[0-9]' || true)
# Positive control: a row this gate MUST see, chosen because it is one of the four historical
# ordering fixes.
printf '%s\n' "$ROWS" | grep -qx '7 73' \
  || { echo "FAIL: esysxlat_row_order: the control row (poll 7→73) was not read — the reader is wrong, not the table"; exit 1; }
printf '%s\n' "$ROWS" | grep -qx '35 101' \
  || { echo "FAIL: esysxlat_row_order: the nanosleep row (35→101) is missing from the table (v6.6.5)"; exit 1; }

# ── the invariant ───────────────────────────────────────────────────────────────────
report=$(printf '%s\n' "$ROWS" | awk '
{ src[NR] = $1; dst[NR] = $2; n = NR }
END {
    bad = 0
    for (i = 2; i <= n; i++)
        for (j = 1; j < i; j++)
            if (src[i] == dst[j]) {
                printf "    RE-CAPTURE  row %d (%d->%d): its SOURCE is the PRODUCT of row %d (%d->%d).\n", i, src[i], dst[i], j, src[j], dst[j]
                printf "                Row %d rewrites x8 to %d, and row %d then matches that value, so every\n", j, dst[j], i
                printf "                %d->%d call is silently reissued as %d. Move row %d ABOVE row %d.\n", src[j], dst[j], dst[i], i, j
                bad++
            }
    printf "RECAP=%d\n", bad
}')
bad=$(printf '%s\n' "$report" | sed -n 's/^RECAP=\([0-9]*\)$/\1/p')
printf '%s\n' "$report" | grep -v '^RECAP=' || true
if [ "${bad:-1}" -ne 0 ]; then
    echo "FAIL: esysxlat_row_order: $bad re-capture(s) in ESYSXLAT's ELF-aarch64 chain ($nrows rows)."
    echo "      The chain has no early exit: a row below another sees the value that one wrote."
    exit 1
fi

# ── one row per source ──────────────────────────────────────────────────────────────
for a in a64 rv64; do
    twice=$(awk '{ print $1 }' "$D/$a" | sort -n | uniq -d | paste -sd' ' -)
    if [ -n "$twice" ]; then
        echo "FAIL: esysxlat_row_order: source(s) with two rows on $a: $twice — on riscv64 only the first ever runs, on aarch64 the second never matches"
        exit 1
    fi
done

# ── the alias band stays last ───────────────────────────────────────────────────────
# The same invariant, restated for the band: an alias row PRODUCES a native number that a compat
# row above it matches.
last_compat=$(printf '%s\n' "$ROWS" | awk '$1 < 1000 { last = NR } END { print last + 0 }')
first_alias=$(printf '%s\n' "$ROWS" | awk '$1 >= 1000 { print NR; exit }')
if [ -n "${first_alias:-}" ] && [ "$first_alias" -lt "$last_compat" ]; then
    echo "FAIL: esysxlat_row_order: an alias-band row (index $first_alias) sits above an x86-compat row (index $last_compat)."
    exit 1
fi

# ── every Linux-side alias the aarch64 peer declares has its renumber row (6.6.12) ──────
# An alias with NO ELF row reaches the kernel verbatim — `svc` with x8=1009 — and answers
# -ENOSYS on every aarch64 Linux host, with a clean build and no diagnostic. The two rules above
# only judge rows that EXIST, so they are blind to a missing one. 6.6.12 added fourteen aliases
# at once (the xattr family 1005..1016, fchown 1055, statx 1291), which is what made the
# declaration-to-row check worth writing: it reads the peer's `SYS_* = 1NNN;` constants and
# requires the row `1NNN -> NNN` for each (the band's spelling is 1000 + native).
PEER=lib/syscalls_aarch64_linux.cyr
[ -f "$PEER" ] || { echo "FAIL: esysxlat_row_order: $PEER missing"; exit 1; }
# Darwin-only occupants: spelled 1000 + the DARWIN number, issued only under
# #ifdef CYRIUS_TARGET_MACOS, so they have no Linux arm by design (the peer's own comment says so).
darwin_only() {
    case "$1" in
    1116) echo "gettimeofday — 1000 + Darwin 116; lib/sys.cyr's macOS sysinfo arm only" ;;
    1202) echo "sysctl — 1000 + Darwin 202; lib/sys.cyr's macOS uname/sysinfo arms only" ;;
    *) echo "" ;;
    esac
}
ALIASES=$(grep -oE 'SYS_[A-Z0-9_]+ = 1[0-9][0-9][0-9];' "$PEER" | sed -E 's/.* = ([0-9]+);/\1/' | sort -n -u)
nal=$(printf '%s\n' "$ALIASES" | grep -c '^[0-9]' || true)
if [ "$nal" -lt 20 ]; then
    echo "FAIL: esysxlat_row_order: read only $nal private-alias constants from $PEER (floor 20, ~90 % of the 22 at 6.6.12) — the scan is broken, not the peer."
    exit 1
fi
amiss=0
for a in $ALIASES; do
    if [ -n "$(darwin_only "$a")" ]; then continue; fi
    want="$a $((a - 1000))"
    if ! printf '%s\n' "$ROWS" | grep -qx "$want"; then
        echo "    MISSING  $PEER declares the alias $a, and ESYSXLAT's ELF arm has no row $a->$((a - 1000))."
        amiss=$((amiss + 1))
    fi
done
for a in 1116 1202; do
    printf '%s\n' "$ALIASES" | grep -qx "$a" || { echo "FAIL: esysxlat_row_order: Darwin-only exemption $a matches no alias in $PEER — remove it"; exit 1; }
done
if [ "$amiss" -ne 0 ]; then
    echo "FAIL: esysxlat_row_order: $amiss alias(es) with no renumber row — each reaches the aarch64 kernel verbatim and answers -ENOSYS."
    exit 1
fi

# ── the table is the chain the compiler emits (6.8.1) ───────────────────────────────
# One variable-number call, so the binary holds the chain exactly once, in its shared stub.
# cmp x8,#imm  = 0xF1000000 | imm<<10 | 8<<5 | 0x1F   -> mask 0xFFC003FF == 0xF100011F
# movz x8,#imm = 0xD2800000 | imm<<5 | 8              -> mask 0xFFE0001F == 0xD2800008
# The Rn / Rd fields are part of the masks on purpose: without them the arg-shift words
# (movz x1/x2/x3, cmp x2) decode into plausible-but-wrong rows. A row's movz is its LAST word:
# the one just before the word its b.ne lands on. poll's row goes on for four words: it traps itself and
# leaves (svc #0; add sp,sp,#16; add x30,x30,#4; ret), esysxlat_fold.sh axis 9.
rc=0; "$CC" < src/main_aarch64.cyr > "$D/cca" 2> "$D/cca.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$D/cca" ] || { echo "FAIL: esysxlat_row_order: the aarch64 cross compiler did not build (rc $rc): $(head -2 "$D/cca.err")"; exit 1; }
chmod +x "$D/cca"
printf 'var n = 3;\nsyscall(n, 0 - 1);\n' > "$D/v.cyr"
rc=0; "$D/cca" < "$D/v.cyr" > "$D/v.bin" 2> "$D/v.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$D/v.bin" ] || { echo "FAIL: esysxlat_row_order: the variable-number probe did not compile (rc $rc): $(head -2 "$D/v.err")"; exit 1; }
od -An -v -tx4 "$D/v.bin" | tr -s ' ' '\n' | grep -v '^$' | awk '
{ w[NR] = strtonum("0x" $0) }
END {
    for (i = 1; i < NR; i++) {
        if (and(w[i], 0xFFC003FF) != 0xF100011F || and(w[i + 1], 0xFF00001F) != 0x54000001) continue
        e = i + 1 + and(rshift(w[i + 1], 5), 0x7FFFF)
        if (w[e - 4] == 0xD4000001 && w[e - 3] == 0x910043FF && w[e - 2] == 0x910013DE && w[e - 1] == 0xD65F03C0) e -= 4
        if (and(w[e - 1], 0xFFE0001F) != 0xD2800008) { print and(rshift(w[i], 10), 0xFFF), "no-movz-x8"; continue }
        print and(rshift(w[i], 10), 0xFFF), and(rshift(w[e - 1], 5), 0xFFFF)
    }
}' > "$D/chain"
printf '%s\n' "$ROWS" > "$D/want"
if ! cmp -s "$D/chain" "$D/want"; then
    echo "FAIL: esysxlat_row_order: the chain the compiler emits is not the table ($(wc -l < "$D/chain") rows decoded, $nrows in it; table < > chain):"
    diff "$D/want" "$D/chain" | head -8 | sed 's/^/      /' || true
    exit 1
fi

echo "PASS esysxlat_row_order: $nrows rows on aarch64, 0 re-captures, one row per source on both architectures, alias band last, all $nal peer aliases renumbered (2 Darwin-only), the emitted chain is the table"
