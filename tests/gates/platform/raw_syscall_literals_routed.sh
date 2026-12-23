#!/bin/sh
# raw_syscall_literals_routed.sh — every raw `syscall(<literal>, …)` in arch-neutral stdlib
# / CLI code is a number ESYSXLAT routes on ELF-aarch64, and (6.8.1) one riscv64 Linux routes too.
#
# v6.6.4. The v6.5.51 raw-literal DIAGNOSTIC is structurally blind to the most dangerous
# class: an x86 number that is a valid-but-DIFFERENT aarch64 syscall (its table is derived
# from the aarch64 peer's declared names, and axis 5 of syscall_xlat_generated.sh pins that
# 63 = x86 uname / aarch64 read must stay SILENT). That is exactly how lib/hashseed.cyr's
# raw 201 (x86 time → aarch64 LISTEN on fd 0), lib/sigil.cyr's raw 63 (uname → read),
# lib/fdlopen.cyr / lib/dynlib.cyr's raw 5/6/158 (fstat/lstat/arch_prctl → setxattr /
# lsetxattr / getgroups) and cbt/build.cyr's raw 110 (getppid → timer_settime, which
# killed every `cyrius run/test` child on native aarch64 since 6.5.19) all shipped.
#
# The allowlist is DERIVED, not maintained: the sources of the rows aarch64 takes from
# src/backend/common/syscall_rows.cyr (tests/gates/syscall_rows.inc; the ≥1000 private-alias
# band included). A site is "arch-neutral" unless it
# sits inside a `#ifdef` of CYRIUS_ARCH_X86 / CYRIUS_ARCH_AARCH64 / CYRIUS_TARGET_AGNOS /
# CYRIUS_TARGET_MACOS / CYRIUS_TARGET_WIN (or the non-Linux side of a TARGET_LINUX guard) —
# a literal under CYRIUS_ARCH_AARCH64 is a NATIVE number by construction and is not judged
# here. Numbers ≥ 0xF000 (the PE reroute band) are exempt too.
#
# riscv64 (6.8.1) is the same scan with its own two rules: 1000 + N is the native call N (it must be one: the committed
# tests/data/syscalls/riscv64.tbl), every number below is x86_64's and needs a row; and the `#else` of an aarch64 guard,
# which never reaches aarch64, does reach riscv64, as the `#else` of a riscv64 guard reaches aarch64. So a site under
# `#ifdef CYRIUS_ARCH_RISCV64` IS judged: a bare `syscall(13, ..)` there is no native number but x86_64's rt_sigaction,
# which has no row, and it answered -38 with this gate green until it was (lib/syscalls.cyr's signal_ignore, 6.8.1).
#
# ⚠ v6.6.6 (bite 24a) — WHAT THIS GATE DOES **NOT** CLAIM, written down because someone
# already assumed it did. The question here is exactly "is this number routed on
# ELF-aarch64". A number that IS routed here can still be the wrong syscall on another
# secondary target, and a green run says nothing about that. `cbt/build.cyr` finalized
# three builds with a raw `syscall(82, …)`; this gate passed it — correctly — because
# ESYSXLAT carries an `82 → renameat(38)` row added at v6.0.68 for that very call site.
# The defect there was that the result was discarded and the portable wrapper
# (`file_rename`) already existed; that is a different question, pinned by
# `tests/gates/toolchain/build_output_rename_checked.sh`.
# ⛔ CORRECTED v6.6.8. This paragraph used to say that re-running this scan with the set
# derived from EMACHO_SYSXLAT's `_msx` rows "reports 22 arch-neutral sites unrouted on
# DARWIN". That count was a SCAN ARTIFACT, reproduced exactly and then taken apart: the
# side_table below means the OPPOSITE on Darwin (it exempts the CYRIUS_TARGET_MACOS if-side
# and scans the CYRIUS_TARGET_LINUX else-side), and a table decode cannot see the parse-time
# reroutes (228, 35, 1700), which have no row. The genuine Darwin defects behind it were five
# literal sites plus a named-constant getcwd no literal scan could see, all fixed at 6.6.8.
# The Darwin axis is its own gate, tests/gates/platform/darwin_syscall_literals_routed.sh,
# which asks the Mach-O compilers per site at the site's real arity instead of decoding.
#
# Anti-vacuous: the derived set must decode ≥ 40 rows, the scan must visit ≥ 500 files and
# find ≥ 200 literal sites, or the run fails rather than reporting "all routed" over nothing.
# mutant: neutral_literal lib/hashseed.cyr - "var _hm_seed = 0;" => "fn _mut_time(): i64 { return syscall(201, 0); }\nvar _hm_seed = 0;" -> "aarch64: 1 arch-neutral raw syscall literal(s)"
# mutant: row_gone src/backend/common/syscall_rows.cyr SYSX_ROWS "    SYSX_ROW(S, 87, 35, SXR_UNLINK_AT);       # unlink -> unlinkat\n" => "" -> "not routed on riscv64"
# mutant: else_of_an_aarch64_guard tests/fixtures/cx_host_dispatch.cyr - "#ifndef CYRIUS_ARCH_RISCV64\n" => "#ifndef CYRIUS_ARCH_SOMETHING\n" -> "riscv64: 40 arch-neutral raw syscall literal(s)"
# mutant: x86_number_in_a_riscv64_arm lib/syscalls.cyr signal_ignore "syscall(1134, signum" => "syscall(13, signum" -> "riscv64: 1 arch-neutral raw syscall literal(s)"
# MUTATION LEDGER, run by hand:
#   * re-introduce `syscall(201, 0)` in lib/hashseed.cyr                    → 1 unrouted, exit 1
#   * restore `syscall(53, 1, 1, 0, &sv)` in result_allocator_via.tcyr      → 1 unrouted, exit 1
#   * restore `syscall(24, 0, 0, 0, 0)` in array_local_threadsafe.cyr       → 1 unrouted, exit 1
#   * drop the string masking                                              → 2 false positives
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
. "$ROOT/tests/gates/syscall_rows.inc"

KR=tests/data/syscalls/riscv64.tbl
[ "$(grep -cE '^[0-9]+ [a-z0-9_]+$' "$KR")" -ge 300 ] || { echo "FAIL: raw_syscall_literals_routed: $KR is missing or short (floor 300 rows)"; exit 1; }

# ── the routed set, off the shared table ────────────────────────────────────────────
_routed() { _r=$(sysx_rows "$1") || return 1; printf '%s\n' "$_r" | awk '{ print $1 }' | sort -n | uniq | tr '\n' ' '; }
RA=$(_routed aarch64) || exit 1
# riscv64 takes 1000 + N for every native call N without a row
RR=$(_routed riscv64) || exit 1
RR="$RR$(awk '/^[0-9]/ { print 1000 + $1 }' "$KR" | tr '\n' ' ')"

# ── the scan ────────────────────────────────────────────────────────────────────────
# The five per-target PEER files and lib/*_win.cyr are excluded BY NAME: each one IS its
# target's definition and is only ever included for that target by lib/syscalls.cyr's
# dispatch, so its numbers are native by construction. lib/syscalls_linux_common.cyr is
# NOT a peer — it is compiled on both Linux arches — so it is scanned (the first cut's
# `syscalls_*` glob exempted it).
# v6.6.5 — SCOPE WIDENED from lib/+cbt/ to the whole source tree. The first cut stopped at
# the shipped stdlib, and tests/ was carrying four live instances of the exact class it
# exists for: result_allocator_via.tcyr's raw 53 (aarch64 fchmodat) took the test's own
# "skipped rather than failed" branch so its whole sock_send group SILENTLY DID NOT RUN on
# ARM; two concurrency fixtures spun on raw 24 (aarch64 dup3) instead of yielding; async_dns
# used raw 44 (aarch64 fstatfs); and fs/defer/toml/sakshi_full cleaned up with raw 87/84
# (timerfd_gettime / sync_file_range), i.e. did nothing. A gate scoped to the code least
# likely to be wrong is the cheap half of a check.
files=$(find lib cbt tests programs benches fuzz \
      \( -name '*.cyr' -o -name '*.tcyr' -o -name '*.bcyr' -o -name '*.fcyr' -o -name '*.scyr' -o -name '*.smcyr' \) \
  | grep -v -E '^lib/syscalls_(x86_64_linux|aarch64_linux|riscv64_linux|macos|windows|x86_64_agnos)\.cyr$|_win\.cyr$|^tests/win/' | sort)
nfiles=$(echo "$files" | wc -l)
[ "$nfiles" -ge 500 ] || { echo "FAIL: raw_syscall_literals_routed: scanned only $nfiles files (want ≥ 500)"; exit 1; }
_scan() {   # _scan <aarch64|riscv64> <routed numbers>
awk -v arch="$1" -v routed="$2" '
BEGIN {
    n = split(routed, r, " "); for (i = 1; i <= n; i++) ok[r[i]] = 1
    sites = 0; bad = 0
}
# Directive spellings mirror src/frontend/lex/pp/directive.cyr EXACTLY: ISIFDEF/ISIFNDEF/ISIF/ISIFPLAT
# want ONE space after the keyword, ISELSE/ISENDIF/ISENDPLAT want a non-identifier byte
# after it, and any other `#…` line is a COMMENT to the preprocessor — so `#ifdef\tX` or
# `#ifdef  X` guards nothing and the code under it is compiled on every target. The first
# cut accepted `[ \t]+` there and exempted what the compiler compiles.
# Per frame: exif = is the if-side exempt (never reaches aarch64-Linux, or is native there),
# exel = is the else-side exempt. `#if <expr>` is neutral (inherits). `#elif` = `#else`.
function side_table(sym, negated,   ifs, els) {
    ifs = 0; els = 0
    if (sym == "CYRIUS_ARCH_X86" || sym == "CYRIUS_TARGET_AGNOS" || sym == "CYRIUS_TARGET_MACOS" \
        || sym == "CYRIUS_TARGET_WIN") { ifs = 1; els = 0 }
    # its own guard. if: aarch64 writes native numbers there, riscv64 the two spellings it has anywhere; else: never this one
    else if (sym == "CYRIUS_ARCH_" toupper(arch)) { ifs = (arch == "riscv64") ? 0 : 1; els = 1 }
    else if (sym == "CYRIUS_ARCH_AARCH64" || sym == "CYRIUS_ARCH_RISCV64") { ifs = 1; els = 0 }   # the other one
    else if (sym == "CYRIUS_TARGET_LINUX") { ifs = 0; els = 1 }
    else { ifs = -1; els = -1 }                                   # unrelated symbol: inherit
    if (negated) { EXIF = els; EXEL = ifs } else { EXIF = ifs; EXEL = els }
}
function push(sym, negated) {
    depth++; side_table(sym, negated)
    inh = (depth > 1) ? ex[depth-1] : 0     # inside an exempt frame everything is exempt
    ex[depth] = inh ? 1 : ((EXIF < 0) ? 0 : EXIF); el[depth] = inh ? 1 : ((EXEL < 0) ? 0 : EXEL)
}
FNR == 1 { depth = 0 }
{
    line = $0; sub(/^[ \t]+/, "", line)
    if (substr(line, 1, 7) == "#ifdef ")  { sym = substr(line, 8); sub(/[^A-Za-z_0-9].*$/, "", sym); push(sym, 0); next }
    if (substr(line, 1, 8) == "#ifndef ") { sym = substr(line, 9); sub(/[^A-Za-z_0-9].*$/, "", sym); push(sym, 1); next }
    if (substr(line, 1, 8) == "#ifplat ") { sym = substr(line, 9); sub(/[^A-Za-z_0-9].*$/, "", sym); push("CYRIUS_ARCH_" toupper(sym), 0); next }
    if (substr(line, 1, 4) == "#if ")     { push("", 0); next }
    if (line ~ /^#else([^A-Za-z_0-9]|$)/ || line ~ /^#elif([^A-Za-z_0-9]|$)/) { if (depth > 0) ex[depth] = el[depth]; next }
    if (line ~ /^#endif([^A-Za-z_0-9]|$)/ || line ~ /^#endplat([^A-Za-z_0-9]|$)/) { if (depth > 0) depth--; next }
    if (line ~ /^#/) next                              # a comment line
    # Strip a trailing comment — only a `#` OUTSIDE a string literal opens one — and MASK
    # the contents of every string literal.
    # ⚠ v6.6.5: the masking is what makes the widened scope usable. Two in-tree files EMBED
    # cyrius source or a syscall number in a STRING. Measured with the masking removed, the
    # widened scope reports exactly two: programs/checks/main.cyr:307 (this gate description,
    # which quotes hashseed raw 201) and :392 (which quotes the 1700 __got reroute). Those are
    # data, not calls this build makes, and platform_win_macho.cyr writes a PE probe source
    # out the same way. A gate that cries wolf is how a real warning gets scrolled past
    # (v6.5.43), so the contents of a string literal are dropped and only the quotes kept.
    # NOTE: no apostrophes in this block — the whole awk program is a single-quoted shell
    # string, and one would end it. That is how the first cut of this edit broke.
    code = ""; inq = 0
    for (k = 1; k <= length(line); k++) {
        c = substr(line, k, 1)
        if (inq) { if (c == "\\") { k++; continue } if (c == "\"") { inq = 0; code = code c } continue }
        if (c == "\"") { inq = 1; code = code c; continue }
        if (c == "#") break
        code = code c
    }
    while (match(code, /syscall\([ \t]*(0x[0-9A-Fa-f]+|[0-9]+)/)) {
        num = substr(code, RSTART + 8, RLENGTH - 8); gsub(/[ \t]/, "", num)
        code = substr(code, RSTART + RLENGTH)
        v = (num ~ /^0x/) ? strtonum(num) : num + 0
        sites++
        if (depth > 0 && ex[depth]) continue
        if (v >= 61440) continue                       # 0xF000+: the PE reroute band
        if (!(v in ok)) { bad++; printf "    UNROUTED  %s:%d  syscall(%s, …) has no route on %s Linux\n", FILENAME, FNR, num, arch }
    }
}
END { printf "SITES=%d BAD=%d\n", sites, bad }
' $files
}
tot=0
for a in aarch64 riscv64; do
    if [ "$a" = aarch64 ]; then report=$(_scan "$a" "$RA"); else report=$(_scan "$a" "$RR"); fi
    sites=$(echo "$report" | sed -n 's/^SITES=\([0-9]*\) BAD=.*/\1/p')
    bad=$(echo "$report" | sed -n 's/^SITES=[0-9]* BAD=\([0-9]*\)/\1/p')
    [ "${sites:-0}" -ge 200 ] || { echo "FAIL: raw_syscall_literals_routed: found only ${sites:-0} literal sites across $nfiles files (want ≥ 200) — the scan matched nothing"; exit 1; }
    echo "$report" | grep -v '^SITES=' || true
    if [ "${bad:-1}" -ne 0 ]; then
        echo "FAIL: raw_syscall_literals_routed: $a: $bad arch-neutral raw syscall literal(s) are not routed on $a Linux ($sites sites scanned)."
        tot=1
    else
        echo "  ok: $a: $sites sites, all routed"
    fi
done
if [ "$tot" -ne 0 ]; then
    echo "      Spell the SYS_* name from the peer (every Linux peer declares it), add the x86 number's row to"
    echo "      src/backend/common/syscall_rows.cyr, or guard the site with #ifdef CYRIUS_ARCH_X86."
    exit 1
fi
echo "PASS raw_syscall_literals_routed: $sites raw literal sites across $nfiles source files (lib cbt tests programs benches fuzz), all routed on aarch64 ($(echo "$RA" | wc -w) numbers) and riscv64 Linux"
