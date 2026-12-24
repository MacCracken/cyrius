#!/bin/sh
# Gate: every cross-OS host leg runs the same three cx checks (6.6.20).
#
# scripts/cross-os-selfhost.sh is release-gate step 4 on REAL hardware. Each host leg builds
# a native cxvm and must run:
#   (a) the portable guest-I/O fixture  `_co_cx.cyx`  → exit 42 (the guest's write() went
#       through that host's syscall translation),
#   (b) the cx thread fixture           `_co_cxt.cyx` → exit 255,
#   (c) the native cycc_cx round trip   src/main_cx.cyr → cycc_cx; `_co_cx.cyr` → a .cyx the
#       same cxvm runs to 42.
# Until 6.6.20 the ach (Intel-Mac) leg staged only `_co_cxt.cyx` and ran (b) alone, though the
# x86-macOS tarball ships both cxvm and cycc_cx — so x86-macOS cx guest I/O and its native cx
# compiler were never run on the hardware, while ecb, pi and cass ran all three. That is the
# one-host-missed shape: a check added to some legs and not the others reads green on the
# host that lacks it. This gate reads the script (it runs nothing remote) and refuses a leg
# that drops any of the three, for every host release-gate.sh walks.
#
# 6.7.16 — and (d), the cx crossos leg: each leg calls `_co_cxw_posix <host>` (`_co_cxw_cass` on cass),
# which runs four tests/tcyr/crossos files on that host's cxvm and judges each against its cx
# assertion count less the rows it names as not run (axis 3); the helpers exist, and the file list
# names all four (issues/archived/2026-10-18-cx-crossos-rows-on-a-windows-host-miss-tmp-and-eacces.md).
# Mutation ledger (measured 6.6.20): the 6.6.19 script → axis 2 red on ach (it stages no
# `_co_cx.cyx`); delete the cass `nat.cyx` line → axis 2 red on cass (c); add a fifth host to
# release-gate.sh's loop with no leg here → axis 1 red. (6.7.16) the pi leg's `_co_cxw_posix pi`
# deleted → axis 3 red on pi; audit_walk_fifo dropped from CO_CXW → axis 3 red.
# 6.7.20 (D16) — the environment files run on every host's cxvm too (getenv_environment and
# env_block_matches_getenv in CO_CXW) and path_which_rules on the POSIX hosts' (CO_CXP, which
# _co_cxw_posix runs and judges), every run with CYRIUS_TEST_ENV=1 as check.sh's suite runner sets it
# (issues/archived/2026-12-12-cx-guest-has-no-environment-on-macos-and-windows-hosts.md). Mutation ledger
# (measured): getenv_environment dropped from CO_CXW → axis 3 red; CO_CXP dropped from _co_cxw_posix's
# run → axis 3 red; the cass run without `set CYRIUS_TEST_ENV=1&&` → axis 3 red.
# 6.7.20 (a11, CYRIUS-2026-0055) — cx_guest_system_roots in CO_CXW: a Windows host's cxvm refuses the Linux
# system roots, a POSIX host's reaches its own. Mutation (measured): dropped from CO_CXW → axis 3 red.
# 6.7.20 (a7) — globals_zero_memory_only in CO_CXW: each host's cxvm reads a version-2 .cyx's zero tail.
# Mutation (measured): dropped from CO_CXW → axis 3 red.
# 6.7.20 (a6) — _co_cxw_cass names each CO_CXP file as not run with its reason (a guest's path_which keeps
# Linux's PATH rules on a Windows host and answers 0 there; the fixtures' /tmp is refused, a11), never a
# silent skip. Mutations (measured): the echo deleted → axis 3 red; the echo with an empty reason → axis 3
# red; the CO_CXP loop dropped from _co_cxw_cass → axis 3 red.
# 6.7.21 (D3's review) — async_relay_moves_back_only_files in CO_CXP: a guest has no fstat, and on ecb's and
# ach's cxvm the relay's move-back took /dev/zero's seek for a move (answered 1, the tail lost). Mutation
# (measured): dropped from CO_CXP → axis 3 red.
# 6.7.22 (a16) — sys_clock_monotonic in CO_CXW: the clocks a guest reads are its host's, so each host's cxvm
# runs the CPU-time and unknown-id rows.
# mutant: clocks_dropped scripts/cross-os-selfhost.sh - "globals_zero_memory_only sys_clock_monotonic\"" => "globals_zero_memory_only\"" -> "does not name sys_clock_monotonic"
# 6.8.2 — rv runs the four like every other host. Through 6.8.1 its compiler had no float emitter, cxvm was refused
# there by name, and this gate had an arm for that. Its native cycc_cx's .cyx must also be x86_64's, byte for byte.
# And (e) for every host: the host-dispatch fixture `_co_cxh.cyx` (exit 77; 78 on cass). The four older legs ran it, but
# nothing here asked for it, so a new leg could leave it out in silence.
# 6.8.2 — and every host of step 4 runs the whole corpus: a host left out of CO_FULL_HOSTS runs tests/tcyr/crossos alone,
# and its leg still ends in LIBTEST_OK. In 6.8.1 rv was such a host.
# mutant: rv_off_the_full_corpus scripts/cross-os-selfhost.sh - "CO_FULL_HOSTS=\"ecb ach pi cass rv\"" => "CO_FULL_HOSTS=\"ecb ach pi cass\"" -> "CO_FULL_HOSTS (ecb ach pi cass) does not name rv"
# mutant: rv_thread_fixture_unstaged scripts/cross-os-selfhost.sh - "\"$CO_TMP\"/_co_cxt.cyx \"$CO_TMP\"/_co_cxh.cyx \"rv:~/$RD/\"" => "\"$CO_TMP\"/_co_cxh.cyx \"rv:~/$RD/\"" -> "the rv leg does not stage _co_cxt.cyx"
# mutant: rv_crossos_files_dropped scripts/cross-os-selfhost.sh - "\n    _co_cxw_posix rv\n" => "\n" -> "the rv leg does not run the cx crossos leg"
# mutant: rv_dispatch_unread scripts/cross-os-selfhost.sh - "(_chrc=0; ./cxvm < _co_cxh.cyx > /dev/null || _chrc=$?; [ $_chrc -eq 77 ]) \\\n      && cat src/main_cx.cyr | ./r1 > cycc_cx && chmod +x cycc_cx \\\n      && cat _co_cx.cyr | ./cycc_cx > _nat.cyx && cmp " => "true \\\n      && cat src/main_cx.cyr | ./r1 > cycc_cx && chmod +x cycc_cx \\\n      && cat _co_cx.cyr | ./cycc_cx > _nat.cyx && cmp " -> "the rv leg does not run the host-dispatch fixture"
# mutant: rv_cyx_unread scripts/cross-os-selfhost.sh - "./cycc_cx > _nat.cyx && cmp _nat.cyx _co_cx.cyx" => "./cycc_cx > _nat.cyx" -> "the rv leg does not hold its native cycc_cx's .cyx"
# 6.8.2 — (f), a guest's command line and its stdin: both helpers run `_co_cxa.cyx` by its path with two arguments and
# judge its exit code (axis 3), so every leg does.
# mutant: cx_args_unread_on_posix scripts/cross-os-selfhost.sh - "  _co_cxa_judge \"$1\" \"$_car\"\n" => "" -> "_co_cxw_posix does not judge a guest's arguments"
# mutant: cx_args_unread_on_cass scripts/cross-os-selfhost.sh - "  _co_cxa_judge cass \"$_car\"\n" => "" -> "_co_cxw_cass does not judge a guest's arguments"
# 6.8.2 — (g), `cyrius run --target=cx` from each host's own CLI: `_co_js` J3 on the POSIX hosts, where the CLI builds
# cycc_cx and cxvm first, and a row of cass's CLI spawns (axis 4).
# mutant: cx_verb_unread_on_posix scripts/cross-os-selfhost.sh - "[ \"$_JRC3\" = 21 ]" => "true" -> "axis 4: _co_js does not judge"
# mutant: cx_verb_unread_on_cass scripts/cross-os-selfhost.sh - "run --target=cx _co_tgt.cyr" => "run _co_tgt.cyr" -> "axis 4: the cass leg"
# 6.7.22 (a12) — atomic_write_flush_answer in CO_CXW: cass's cxvm hands a guest -22 for a flush Windows
# refuses (programs/cxvm.cyr _cx_host_flushed). Mutation (measured): dropped from CO_CXW → axis 3 red.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CO=scripts/cross-os-selfhost.sh
RG=scripts/release-gate.sh
fail() { echo "FAIL: cross_os_legs_cx_parity: $1"; exit 1; }
[ -f "$CO" ] || fail "$CO missing"
[ -f "$RG" ] || fail "$RG missing"

# ── axis 1: the host list is release-gate step 4's; each host has a leg, on the whole corpus ─
HOSTS=$(sed -n 's/^for H in \([a-z0-9 ]*\); do$/\1/p' "$RG" | head -1)
[ -n "$HOSTS" ] || fail "axis 1: cannot read step 4's host loop from $RG"
_full=$(sed -n 's/^CO_FULL_HOSTS="\([a-z0-9 ]*\)"$/\1/p' "$CO")
_nh=0
for h in $HOSTS; do
    case " $_full " in *" $h "*) ;; *) fail "axis 1: CO_FULL_HOSTS ($_full) does not name $h, so its leg runs a subset of the corpus" ;; esac
    grep -q "^  $h)\$" "$CO" || fail "axis 1: release-gate walks '$h' but $CO has no '  $h)' leg"
    _nh=$((_nh + 1))
done
[ "$_nh" -ge 5 ] || fail "axis 1: only $_nh host(s) read from step 4 ($HOSTS) — expected at least ecb ach cass pi rv"

# ── axis 2: each leg stages the fixtures and runs (a), (b), (c) and (e) ─────────────────
leg() { awk -v h="  $1)" '$0 == h { on = 1; next } on && /^    ;;$/ { exit } on { print }' "$CO"; }
for h in $HOSTS; do
    L=$(leg "$h")
    [ -n "$L" ] || fail "axis 2: empty leg for $h"
    for f in _co_cx.cyx _co_cx.cyr _co_cxt.cyx _co_cxh.cyx; do
        printf '%s\n' "$L" | grep -E '^ *scp ' | grep -qF "$f" || fail "axis 2: the $h leg does not stage $f"
    done
    printf '%s\n' "$L" | grep -E 'cxvm(\.exe)? < _co_cx\.cyx' | grep -q '42' ||
        fail "axis 2: the $h leg does not run the guest-I/O fixture _co_cx.cyx to exit 42 (a)"
    printf '%s\n' "$L" | grep -E 'cxvm(\.exe)? < _co_cxt\.cyx' | grep -q '255' ||
        fail "axis 2: the $h leg does not run the cx thread fixture _co_cxt.cyx to exit 255 (b)"
    if [ "$h" = cass ]; then want=78; else want=77; fi
    printf '%s\n' "$L" | grep -E 'cxvm(\.exe)? < _co_cxh\.cyx' | grep -q "$want" ||
        fail "axis 2: the $h leg does not run the host-dispatch fixture _co_cxh.cyx to exit $want (e)"
    printf '%s\n' "$L" | grep -qE 'src[/\\]main_cx\.cyr( \| \./[a-z0-9_]+)? > cycc_cx' ||
        fail "axis 2: the $h leg does not build its native cycc_cx from src/main_cx.cyr (c)"
    printf '%s\n' "$L" | grep -qE 'cycc_cx(\.exe)? < _co_cx\.cyr > _?nat\.cyx|_co_cx\.cyr \| \./cycc_cx > _?nat\.cyx' ||
        fail "axis 2: the $h leg does not compile _co_cx.cyr with its native cycc_cx (c)"
    printf '%s\n' "$L" | grep -E 'cxvm(\.exe)? < _?nat\.cyx' | grep -q '42' ||
        fail "axis 2: the $h leg does not run its cycc_cx output to exit 42 (c)"
    [ "$h" != rv ] || printf '%s\n' "$L" | grep -qF './cycc_cx > _nat.cyx && cmp _nat.cyx _co_cx.cyx' ||
        fail "axis 2: the rv leg does not hold its native cycc_cx's .cyx to x86_64's bytes (c)"
done

# ── axis 3 (6.7.16): each leg runs the cx crossos leg (d) ───────────────────────────────
grep -q '^_co_cxw_posix() {$' "$CO" || fail "axis 3: $CO defines no _co_cxw_posix"
grep -q '^_co_cxw_cass() {$' "$CO" || fail "axis 3: $CO defines no _co_cxw_cass"
_cxw=$(sed -n 's/^CO_CXW="\(.*\)"$/\1/p' "$CO" | head -1)
for f in pe_open_failure_errno open_flags_per_target atomic_write_temp_exclusive audit_walk_fifo \
    getenv_environment env_block_matches_getenv cx_guest_system_roots globals_zero_memory_only \
    atomic_write_flush_answer sys_clock_monotonic; do
    case " $_cxw " in *" $f "*) ;; *) fail "axis 3: CO_CXW ($_cxw) does not name $f" ;; esac
    [ -f "tests/tcyr/crossos/$f.tcyr" ] || fail "axis 3: CO_CXW names $f, which tests/tcyr/crossos/ lacks"
done
_cxp=$(sed -n 's/^CO_CXP="\(.*\)"$/\1/p' "$CO" | head -1)
for f in path_which_rules async_relay_moves_back_only_files; do
    case " $_cxp " in *" $f "*) ;; *) fail "axis 3: CO_CXP ($_cxp) does not name $f (the POSIX hosts' cxvm)" ;; esac
    [ -f "tests/tcyr/crossos/$f.tcyr" ] || fail "axis 3: CO_CXP names $f, which tests/tcyr/crossos/ lacks"
done
# _co_cxw_posix runs and judges CO_CXW and CO_CXP, each run with CYRIUS_TEST_ENV=1; _co_cxw_cass sets it too.
_px=$(awk '/^_co_cxw_posix\(\) \{$/ { on = 1 } on { print } on && /^}$/ { exit }' "$CO")
printf '%s\n' "$_px" | grep -q 'for f in $CO_CXW $CO_CXP; do' || fail "axis 3: _co_cxw_posix does not run CO_CXP's files"
printf '%s\n' "$_px" | grep -q '_co_cxw_judge "$1" "$CO_CXW $CO_CXP"' || fail "axis 3: _co_cxw_posix does not judge CO_CXP's files"
printf '%s\n' "$_px" | grep -q 'CYRIUS_TEST_ENV=1 \.\./cxvm' || fail "axis 3: _co_cxw_posix runs cxvm without CYRIUS_TEST_ENV=1"
_cx=$(awk '/^_co_cxw_cass\(\) \{$/ { on = 1 } on { print } on && /^}$/ { exit }' "$CO")
printf '%s\n' "$_cx" | grep -q 'set CYRIUS_TEST_ENV=1&& \.\.\\cxvm\.exe' || fail "axis 3: _co_cxw_cass runs cxvm.exe without CYRIUS_TEST_ENV=1"
# (f) a guest's arguments and its stdin
grep -q '^cat "$CO_TMP"/_co_cxa.cyr | "$CO_TMP"/_co_ccx > "$CO_TMP"/_co_cxa.cyx$' "$CO" || fail "axis 3: $CO does not build _co_cxa.cyx (f)"
printf '%s\n' "$_px" | grep -qF "./cxvm _co_cxa.cyx one 'two words'" || fail "axis 3: _co_cxw_posix does not run a guest with arguments (f)"
printf '%s\n' "$_px" | grep -qx '  _co_cxa_judge "$1" "$_car"' || fail "axis 3: _co_cxw_posix does not judge a guest's arguments (f)"
printf '%s\n' "$_cx" | grep -qF 'cxvm.exe _co_cxa.cyx one "two words" < _co_cxa.in' || fail "axis 3: _co_cxw_cass does not run a guest with arguments (f)"
printf '%s\n' "$_cx" | grep -qx '  _co_cxa_judge cass "$_car"' || fail "axis 3: _co_cxw_cass does not judge a guest's arguments (f)"
# _co_cxw_cass names each CO_CXP file as not run, with its reason (6.7.20's a6): a file the leg does not
# run there is said by name, never skipped in silence.
printf '%s\n' "$_cx" | grep -q '^  for _f in \$CO_CXP; do$' || fail "axis 3: _co_cxw_cass does not walk CO_CXP to name its files as not run"
printf '%s\n' "$_cx" | grep -qE '^    echo "  cx crossos: cass \$_f — not run: .{20,}"$' ||
    fail "axis 3: _co_cxw_cass does not name each CO_CXP file as not run with its reason (a silent skip)"
for h in $HOSTS; do
    L=$(leg "$h")
    if [ "$h" = cass ]; then want='_co_cxw_cass'; else want="_co_cxw_posix $h"; fi
    printf '%s\n' "$L" | grep -qx " *$want" || fail "axis 3: the $h leg does not run the cx crossos leg ($want) (d)"
done

# ── axis 4 (6.8.2): each host's CLI runs a cx program (g) ───────────────────────────────
_js=$(awk '/^_co_js\(\) \{$/ { on = 1 } on { print } on && /^}$/ { exit }' "$CO")
printf '%s\n' "$_js" | grep -qF "run --target=cx t.cyr" || fail "axis 4: _co_js does not run a cx program (J3)"
printf '%s\n' "$_js" | grep -qF '[ "$_JRC3" = 21 ]' || fail "axis 4: _co_js does not judge the cx program's exit code (J3)"
for h in $HOSTS; do
    L=$(leg "$h")
    if [ "$h" = cass ]; then
        printf '%s\n' "$L" | grep -F 'run --target=cx _co_tgt.cyr' | grep -q 'NEQ 21' || fail "axis 4: the cass leg does not run a cx program from cyrius.exe to exit 21"
    else
        printf '%s\n' "$L" | grep -qE "^ *_co_js $h " || fail "axis 4: the $h leg does not run _co_js"
    fi
done

echo "PASS: cross_os_legs_cx_parity ($_nh legs, each on the whole corpus: $HOSTS — guest I/O, thread and host-dispatch fixtures, native cycc_cx round trip, the cx crossos files, a guest's arguments, cyrius run --target=cx)"
