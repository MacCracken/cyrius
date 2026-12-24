#!/bin/sh
# FORK SHARED BLOCKS — code every compiler driver needs lives in ONE place.
#
# WHY (6.6.20): each src/main*.cyr fork is a hand copy, and a hand copy drifts — the --syntax-only,
# --pie and _strict_mode findings of the same release were all one fork's copy diverging from the
# others'. Three blocks that had stayed identical only by care now have one copy each:
#   regions — the heap-region bases + caps (`_fixup_base = S + 0x107B000;` … `_codebuf_cap`),
#             45 lines byte-identical in six drivers, now src/common/heap_regions.cyr, included
#             at the same spot (a text splice: every fork's compiler stayed byte-identical).
#             main_cx.cyr keeps its own: cx's codebuf and fixup table are different regions.
#   main    — the `fn main` auto-call lookup. main.cyr and main_win.cyr called
#             `_find_fn_by_name(S, "main", 4)`; main_aarch64, _macho, _native and main_x86_macho
#             open-coded the same five-deep byte compare.
#   cmdline — main_cx.cyr's Linux and agnos arms carried two verbatim /proc/self/cmdline scans;
#             one helper (_cx_cmdline_flags) served both. 6.7.16: it is the Linux arm's alone —
#             agnos has no /proc, so its cycc_cx reads the init stack with macOS
#             (_ARGV_FLAGS_MACHO; agnos_peer_fake_kernel.sh axis 14 C3 / C4). The READ itself has one
#             copy, src/common/util.cyr's _cmdline_read (to EOF, into a 2 MiB mapping; a full
#             one refused by name). The five /proc drivers each read 255 bytes into their own
#             buffer, and each cut a TS path past byte 255 (emit_js_per_host_fork.sh axis 5).
#             No src/main*.cyr names /proc/self/cmdline; each /proc driver calls the reader once.
# Plus runtime rows, because the lookup swap changes code: on every driver this box can run whose
# output needs no wine, and on the ones compiled by themselves for their own host (qemu), a program
# whose `fn main` follows a `fn mainframe` exits with main's 42, and one with only `fn mai` exits
# with its last value.
#
# MUTATION LEDGER (6.6.20, scratch copies of src/, never the repo):
#   real tree                                                     -> GREEN
#   main_win.cyr's include replaced by the 45-line block inline   -> RED "regions: src/main_win.cyr assigns"
#   main_aarch64.cyr restored to its pre-6.6.20 copy             -> RED "main: src/main_aarch64.cyr open-codes"
#                                                                    + "only 5 drivers look `main` up" + regions
#   (6.7.16) main_aarch64.cyr opens /proc/self/cmdline itself again -> RED "the files whose code
#                                                                    opens /proc/self/cmdline are …"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT" || { echo "FAIL: fork_shared_blocks_single_copy: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: fork_shared_blocks_single_copy: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fork_shared_blocks_single_copy: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0
fail=0; rows=0
bad() { echo "  FAIL: fork_shared_blocks_single_copy $1"; fail=$((fail + 1)); }
code() { sed 's/#.*//' "$1"; }   # comment-stripped (an `include "…"` line has no `#` in it)
# has FILE GREP-ARGS…: FILE's code matches. The code is written to a file and grepped THERE: under
# `bash -eo pipefail` a `code FILE | grep -q` read a MATCH as a miss whenever grep stopped before sed had
# written the file (sed died of SIGPIPE, the pipeline's status 141) — the cmdline row read util.cyr's
# early `/proc/self/cmdline` as absent on 2 of 3 runs. CHANGELOG [6.7.20]
has() { _hf=$1; shift; code "$_hf" > "$T/code.txt"; grep -q "$@" "$T/code.txt"; }

H=src/common/heap_regions.cyr
rows=$((rows + 1))
if [ ! -f "$H" ] || ! has "$H" '^_fixup_base = S + 0x107B000;' || ! has "$H" '^_codebuf_cap = 8388608;'; then
    bad "regions: $H is missing or no longer holds the region block"
fi

n=0; nmain=0
for f in src/main*.cyr; do
    [ "$f" = src/main_cx.cyr ] && continue
    n=$((n + 1)); rows=$((rows + 2))
    inc=$(code "$f" | grep -c '^include "src/common/heap_regions.cyr"' || true)
    [ "$inc" = 1 ] || bad "regions: $f includes $H $inc time(s) (want 1)"
    if has "$f" -E '^(_fixup_base = S \+ 0x107B000|_fnt_names = S \+|_codebuf_cap = 8388608|_var_cap = 8192);'; then
        bad "regions: $f assigns the region bases itself again — they live in $H"
    fi
    if has "$f" '0xEC00000 + _main_noff'; then
        bad "main: $f open-codes the \`main\` lookup — call _find_fn_by_name(S, \"main\", 4)"
    fi
    if has "$f" '_find_fn_by_name(S, "main", 4)'; then nmain=$((nmain + 1)); fi
done
# Floors: the drivers that existed when this landed. A glob that broke must not score green.
rows=$((rows + 1))
[ "$n" -ge 6 ] || bad "regions: only $n non-cx src/main*.cyr drivers found (floor 6)"
[ "$nmain" -ge 6 ] || bad "main: only $nmain drivers look \`main\` up through _find_fn_by_name (floor 6)"

rows=$((rows + 1))
c=$(code src/main_cx.cyr | grep -c '^fn _cx_cmdline_flags(' || true)
[ "$c" = 1 ] || bad "cmdline: src/main_cx.cyr defines _cx_cmdline_flags $c time(s) (want 1: one scan, its Linux arm's)"
# 6.7.16 — one /proc/self/cmdline reader: the only src/ file whose code names the path is
# src/common/util.cyr, and each /proc driver reads through _cmdline_read once.
rows=$((rows + 1))
pf=$(for f in $(find src -name '*.cyr' | sort); do has "$f" '"/proc/self/cmdline"' && echo "$f"; done; true)   # 6.7.19: the loop's last miss is no `set -e` exit
[ "$pf" = src/common/util.cyr ] || bad "cmdline: the files whose code opens /proc/self/cmdline are '$(echo $pf)' (want only src/common/util.cyr, _cmdline_read)"
nproc=0
for d in $(drivers here!=none); do
    f="src/$d.cyr"; nproc=$((nproc + 1))
    rows=$((rows + 1))
    c=$(code "$f" | grep -c '_cmdline_read()' || true)
    [ "$c" = 1 ] || bad "cmdline: $f calls _cmdline_read() $c time(s) (want 1)"
done

# ── runtime: the auto-call still finds exactly `main` ───────────────────────────────────
printf 'fn mainframe(): i64 { return 7; }\nfn main(): i64 { return 42; }\n' > "$T/mm.cyr"
printf 'fn mai(): i64 { return 7; }\nvar x = 3;\n' > "$T/nm.cyr"
mkdir "$T/cc"
drv_legs "$T/cc" runs!=wine || { echo "FAIL: fork_shared_blocks_single_copy: $DRV_WHY"; exit 1; }
# mainrow <label> <compiler> <driver> <program> <want> <what>
mainrow() {
    rows=$((rows + 1))
    r=0; "$2" < "$T/$4.cyr" > "$T/$4" 2> "$T/$4.err" || r=$?
    if [ "$r" != 0 ] && drv_notyet "$3" "$T/$4.err"; then drv_notyet_row "main $1: $6"; return; fi
    if [ "$r" != 0 ] || [ ! -s "$T/$4" ]; then bad "main $1: $6 does not compile: $(head -1 "$T/$4.err")"; return; fi
    if ! drv_runs "$3"; then echo "  SKIP (named): main $1 — $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); return; fi
    r=0; drv_run "$3" "$T/cc" "$T/$4" < /dev/null > /dev/null 2>&1 || r=$?
    [ "$r" = "$5" ] || bad "main $1: $6 exited $r (want $5)"
}
while IFS='|' read -r l c d; do
    mainrow "$l" "$c" "$d" mm 42 "fn main after fn mainframe"
    mainrow "$l" "$c" "$d" nm 3 "no fn main (only fn mai)"
done < "$T/cc/legs"
sed 's/^/  SKIP (named): runtime main rows — /' "$T/cc/legs.skip"
GATE_SKIPS=$((${GATE_SKIPS:-0} + $(grep -c . "$T/cc/legs.skip" || true)))

if [ "$fail" -ne 0 ]; then echo "FAIL fork_shared_blocks_single_copy: $fail of $rows row(s) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: fork_shared_blocks_single_copy — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS fork_shared_blocks_single_copy: $rows rows — one heap-region block ($n drivers), one \`main\` lookup ($nmain drivers), one cx cmdline scan, one /proc/self/cmdline reader ($nproc drivers); the auto-call finds exactly \`main\`$DRV_NOTYET_SAID"
exit 0
