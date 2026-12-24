#!/bin/sh
# Gate: the sidecar verify compiles for agnos and riscv64 Linux too, the two targets that are checked and not
# required, and a partial-target owner is never an in-unit declarer that failed there (6.6.18, D3; riscv64: 6.8.2).
#
# ⛔ WHAT IT DID BEFORE. The verify compiled five targets (x86_64 Linux / Windows / macOS,
# aarch64 Linux / macOS) — never agnos, although 10 of the 12 folds (49 ecosystem bundles)
# carry `#ifdef CYRIUS_TARGET_AGNOS` arms. And a name undefined on SOME targets whose declarer
# was already in the unit read as "the target's own gap, nothing to add": mabda includes
# lib/syscalls.cyr, whose peers declare O_RDWR, but on agnos only lib/io.cyr's agnos arm
# defines it — so `io` was never found, and mabda's sidecar (once the [deps] union stopped
# hiding it, D4) failed on agnos with O_RDWR undefined. Through 6.8.1 riscv64 was the same gap: cycc_riscv64
# existed, and a leaf only a riscv64 arm needs was in no sidecar.
#
# Axes
#   a  a module that calls clock_now_ns() ONLY inside `#ifdef CYRIUS_TARGET_AGNOS`, nothing
#      declared: the sidecar names `chrono` (old: no sidecar at all)
#   b  mabda's shape — includes lib/syscalls.cyr and returns O_RDWR: the sidecar names `io`, and
#      the sidecar + bundle compile clean with CYRIUS_TARGET_AGNOS=1 (old: `syscalls` only)
#   c  a NON-symbol failure on agnos ALONE (an agnos-only include of a missing file) is a NAMED
#      WARNING, not a refusal: rc 0, the sidecar is written, the warning names x86_64-agnos.
#      The required targets stay authoritative, so a producer never built for agnos is not
#      refused at its pin bump (critic #4).
#   d  the anti-vacuous half of (c): the same failure on a REQUIRED target (Windows) still
#      refuses — rc != 0, no sidecar.
#   e  (a) for riscv64: clock_now_ns() called only inside `#ifdef CYRIUS_ARCH_RISCV64` records `chrono`
#   f  (c) for riscv64: rc 0, the sidecar written, the warning names riscv64-linux and not agnos
#   g  both fail at once, in a verify of more than one round: one warning each, not one a round; and a name nothing
#      defines is undefined on "every target", which leaves the two that reported nothing out; so does -v's line for a
#      leaf a round adds (it listed the other targets one by one)
#   h  no cycc_riscv64 beside the CLI: a refusal that names the target and the file, rc 1, no sidecar. The answer never
#      depends on which compilers a box has, as with cycc_aarch64 (the same row, for it)
#   i  the warning is said for each bundle of `--all`, and is true of one that needs no leaf (it has no sidecar) and
#      under `--check`, which writes nothing: it said "the sidecar is written"
#
# MUTATION (programs/dev/mutate.cyr runs these): agnos, or riscv64, not a target; a declarer in the unit that failed
# there taken as the owner; an agnos-only or a riscv64-only failure refusing; any one-target failure only warning; the
# warning said every round; the skipped targets counted among "every"; a missing compiler passed over.
# mutant: five_targets cbt/commands/distlib/targets.cyr - "var _DL_TGT_N = 7;" => "var _DL_TGT_N = 5;" -> "axis a: an agnos-only clock_now_ns()"
# mutant: six_targets cbt/commands/distlib/targets.cyr - "var _DL_TGT_N = 7;" => "var _DL_TGT_N = 6;" -> "axis e: a riscv64-only clock_now_ns()"
# mutant: peer_settles cbt/commands/distlib/verify.cyr _distlib_symbol_owner "if (_distlib_vec_has_n(leaves, unit_n, owner) == 1 || _distlib_vec_has_n(leaves, unit_n, raw) == 1) { continue; }" => "if (_distlib_vec_has_n(leaves, unit_n, owner) == 1 || _distlib_vec_has_n(leaves, unit_n, raw) == 1) { return 1; }" -> "axis b: mabda's shape did not record 'io'"
# mutant: agnos_refuses cbt/commands/distlib/targets.cyr _distlib_tgt_required "t == 5 || t == 6" => "t == 6" -> "axis c: an agnos-ONLY non-symbol failure refused"
# mutant: riscv64_refuses cbt/commands/distlib/targets.cyr _distlib_tgt_required "t == 5 || t == 6" => "t == 5" -> "axis f: a riscv64-ONLY non-symbol failure refused"
# mutant: all_warn cbt/commands/distlib/targets.cyr _distlib_tgt_required "return 1;" => "return 0;" -> "axis d: a Windows-only non-symbol failure exited 0"
# mutant: said_every_round cbt/commands/distlib/targets.cyr _distlib_target_collect "_dl_opt_warned = _dl_opt_warned | (1 << t);" => "" -> "axis g: x86_64-agnos is warned of"
# mutant: said_once_for_all_bundles cbt/commands/distlib/unit.cyr _distlib_verify_leaves "_dl_opt_warned = 0;" => "" -> "axis i: --all"
# mutant: sidecar_claimed cbt/commands/distlib/targets.cyr _distlib_target_collect "not required: a leaf" => "not required: the sidecar is written, and a leaf" -> "axis i: the warning says"
# mutant: one_said_for_both cbt/commands/distlib/targets.cyr _distlib_target_collect "(_dl_opt_warned & (1 << t)) == 0" => "_dl_opt_warned == 0" -> "axis g: riscv64-linux is warned of"
# mutant: skipped_counted cbt/commands/distlib/verify.cyr _distlib_report_unowned "_distlib_tgt_all(_dl_vskip)" => "_distlib_tgt_all(0)" -> "axis g: the name nothing defines"
# mutant: trace_counts_skipped cbt/commands/distlib/targets.cyr _distlib_verify_trace "_distlib_tgt_all(_dl_opt_skip)" => "_distlib_tgt_all(0)" -> "axis g: -v does not say"
# mutant: missing_passed_over cbt/commands/distlib/targets.cyr _distlib_verify_host_ok "if (file_exists(cc) == 0) {" => "if (file_exists(cc) == 0 && _distlib_tgt_required(t) == 1) {" -> "axis h: with no cycc_riscv64"
# CHANGELOG [6.7.22]
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CYRIUS=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
[ -x "$CYRIUS" ] || CYRIUS=$(command -v cyrius)
HOMEDIR=${CYRIUS_HOME:-"$HOME/.cyrius"}
VER=$(cat "$ROOT/VERSION")
SNAP="$HOMEDIR/versions/$VER/lib"
[ -d "$SNAP" ] || SNAP="$HOMEDIR/lib"
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: distlib_sidecar_agnos_target: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: distlib_sidecar_agnos_target: $1"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
# The CLI with the compilers `cyrius distlib` runs beside it, from this tree.
. "$ROOT/tests/gates/cli_stage.inc"
stage_cli "$WORK/tools" "$CYRIUS"
CYRIUS="$WORK/tools/cyrius"
[ -d "$SNAP" ] || { echo "SKIP: distlib_sidecar_agnos_target: no stdlib snapshot at $SNAP"; exit 77; }

mkproj() {  # mkproj <dir> <body of src/lib.cyr>   — nothing declared
    d="$WORK/$1"; mkdir -p "$d/src"
    printf '[package]\nname = "agp"\nversion = "0.1.0"\ncyrius = "%s"\n\n[lib]\nmodules = ["src/lib.cyr"]\n' "$VER" > "$d/cyrius.cyml"
    printf '%s\n' "$2" > "$d/src/lib.cyr"
    echo "$d"
}
run_distlib() { ( cd "$1" && shift && CYRIUS_HOME="$HOMEDIR" CYRIUS_RESOLVED=1 "$CYRIUS" distlib "$@" 2>&1 ); }
leaves() { grep -v '^#' "$1/dist/agp.deps" 2>/dev/null | tr '\n' ' '; }

# ── axis a ───────────────────────────────────────────────────────────────────────────
A=$(mkproj a 'fn agp_now(): i64 {
#ifdef CYRIUS_TARGET_AGNOS
    return clock_now_ns();
#endif
    return 0;
}')
rc=0; OA=$(run_distlib "$A") || rc=$?
[ "$rc" -eq 0 ] || fail "axis a: distlib exited $rc: $(echo "$OA" | head -3)"
grep -qx 'chrono' "$A/dist/agp.deps" 2>/dev/null || fail "axis a: an agnos-only clock_now_ns() did not record 'chrono': [$(leaves "$A")] — agnos is not a verify target"

# ── axis b ───────────────────────────────────────────────────────────────────────────
B=$(mkproj b 'include "lib/syscalls.cyr"
fn agp_mode(): i64 { return O_RDWR; }')
rc=0; OB=$(run_distlib "$B") || rc=$?
[ "$rc" -eq 0 ] || fail "axis b: distlib exited $rc: $(echo "$OB" | head -3)"
grep -qx 'io' "$B/dist/agp.deps" 2>/dev/null || fail "axis b: mabda's shape did not record 'io' for O_RDWR on agnos: [$(leaves "$B")] — the in-unit syscalls peers short-circuited the owner search"
E="$WORK/entry_b.cyr"; : > "$E"
for l in $(grep -v '^#' "$B/dist/agp.deps"); do printf 'include "lib/%s.cyr"\n' "$l" >> "$E"; done
cat "$B/dist/agp.cyr" >> "$E"
mkdir -p "$WORK/u" && ln -s "$SNAP" "$WORK/u/lib"
crc=0; ( cd "$WORK/u" && CYRIUS_TARGET_AGNOS=1 "$WORK/tools/cycc" < "$E" > "$WORK/out_b" 2> "$WORK/err_b" ) || crc=$?
und=$(grep -o "undefined [a-z]* '[^']*'" "$WORK/err_b" | sort -u | tr '\n' ' ' || true)
[ "$crc" -eq 0 ] && [ -z "$und" ] || fail "axis b: the sidecar + bundle do not compile clean for agnos (rc $crc): $und $(grep -i error "$WORK/err_b" | head -2)"

# ── axis c ───────────────────────────────────────────────────────────────────────────
C=$(mkproj c '#ifdef CYRIUS_TARGET_AGNOS
include "lib/no_such_leaf_agnos_zz.cyr"
#endif
fn agp_c(x): i64 { return strlen(x); }')
rc=0; OC=$(run_distlib "$C") || rc=$?
[ "$rc" -eq 0 ] || fail "axis c: an agnos-ONLY non-symbol failure refused the sidecar (rc $rc) — agnos must warn, not refuse: $(echo "$OC" | grep -i error | head -3)"
[ -f "$C/dist/agp.deps" ] || fail "axis c: no sidecar written: $(echo "$OC" | head -3)"
grep -qx 'string' "$C/dist/agp.deps" || fail "axis c: the required targets' need 'string' is missing: [$(leaves "$C")]"
echo "$OC" | grep -q 'does not compile for x86_64-agnos' || fail "axis c: the agnos-only failure was not NAMED: $(echo "$OC" | head -4)"

# ── axis d ───────────────────────────────────────────────────────────────────────────
D=$(mkproj d '#ifdef CYRIUS_TARGET_WIN
include "lib/no_such_leaf_win_zz.cyr"
#endif
fn agp_d(x): i64 { return strlen(x); }')
rc=0; OD=$(run_distlib "$D") || rc=$?
[ "$rc" -ne 0 ] || fail "axis d: a Windows-only non-symbol failure exited 0 — only agnos and riscv64 are not required"
[ -f "$D/dist/agp.deps" ] && fail "axis d: a sidecar was written although x86_64-windows does not compile: [$(leaves "$D")]"
echo "$OD" | grep -q 'does not compile for x86_64-windows' || fail "axis d: the refusal did not name the target: $(echo "$OD" | grep -i error | head -3)"

# ── axis e ───────────────────────────────────────────────────────────────────────────
E=$(mkproj e 'fn agp_now(): i64 {
#ifdef CYRIUS_ARCH_RISCV64
    return clock_now_ns();
#endif
    return 0;
}')
rc=0; OE=$(run_distlib "$E") || rc=$?
[ "$rc" -eq 0 ] || fail "axis e: distlib exited $rc: $(echo "$OE" | sed -n 1,3p)"
grep -qx 'chrono' "$E/dist/agp.deps" 2>/dev/null || fail "axis e: a riscv64-only clock_now_ns() did not record 'chrono': [$(leaves "$E")] — riscv64 is not a verify target"

# ── axis f ───────────────────────────────────────────────────────────────────────────
F=$(mkproj f '#ifdef CYRIUS_ARCH_RISCV64
include "lib/no_such_leaf_rv_zz.cyr"
#endif
fn agp_f(x): i64 { return strlen(x); }')
rc=0; OF=$(run_distlib "$F") || rc=$?
[ "$rc" -eq 0 ] || fail "axis f: a riscv64-ONLY non-symbol failure refused the sidecar (rc $rc): $(echo "$OF" | grep -i error | sed -n 1,3p)"
[ "$(leaves "$F")" = "string " ] || fail "axis f: the sidecar is [$(leaves "$F")], not [string ]"
echo "$OF" | grep -q '^warn: distlib: .*does not compile for riscv64-linux (above).*checked, not required' || fail "axis f: the riscv64-only failure was not NAMED: $(echo "$OF" | sed -n 1,4p)"
echo "$OF" | grep -q 'no_such_leaf_rv_zz' || fail "axis f: the compiler's own error is not shown: $(echo "$OF" | sed -n 1,4p)"
if echo "$OF" | grep -q 'agnos'; then fail "axis f: agnos is named for a riscv64-only failure: $(echo "$OF" | grep agnos)"; fi

# ── axis g ───────────────────────────────────────────────────────────────────────────
GG=$(mkproj g '#ifdef CYRIUS_ARCH_RISCV64
include "lib/no_such_leaf_rv_zz.cyr"
#endif
#ifdef CYRIUS_TARGET_AGNOS
include "lib/no_such_leaf_agnos_zz.cyr"
#endif
fn agp_g(x): i64 { return strlen(x) + zz_hook_of_the_consumer(x); }')
rc=0; OG=$(run_distlib "$GG") || rc=$?
[ "$rc" -eq 0 ] || fail "axis g: agnos and riscv64 failing together refused the sidecar (rc $rc): $(echo "$OG" | grep -i error | sed -n 1,3p)"
[ "$(leaves "$GG")" = "string " ] || fail "axis g: the sidecar is [$(leaves "$GG")], not [string ] (a leaf recorded, so the verify had a second round)"
for t in x86_64-agnos riscv64-linux; do
    n=$(echo "$OG" | grep -c "^warn: distlib: .*does not compile for $t " || true)
    [ "$n" = 1 ] || fail "axis g: $t is warned of $n times, not once a bundle: $(echo "$OG" | grep '^warn' | cut -c1-120)"
done
echo "$OG" | grep -qx '  zz_hook_of_the_consumer (every target)' || fail "axis g: the name nothing defines is not undefined on 'every target': $(echo "$OG" | grep zz_hook)"
rc=0; OV=$(run_distlib "$GG" -v) || rc=$?
echo "$OV" | grep -qxF "  sidecar verify round 1: string recorded for 'strlen' (every target)" || fail "axis g: -v does not say 'every target' for a leaf that each target that reported needs (rc $rc): $(echo "$OV" | grep 'verify round')"

# ── axis h ───────────────────────────────────────────────────────────────────────────
for x in $STAGE_CROSS; do
    H=$(mkproj "h_$x" 'fn agp_h(x): i64 { return strlen(x); }')
    mv "$WORK/tools/cycc_$x" "$WORK/kept"
    rc=0; OH=$(run_distlib "$H") || rc=$?
    mv "$WORK/kept" "$WORK/tools/cycc_$x"
    [ "$rc" -eq 1 ] || fail "axis h: with no cycc_$x beside it distlib exited $rc, not 1: $(echo "$OH" | sed -n 1,3p)"
    [ ! -f "$H/dist/agp.deps" ] || fail "axis h: with no cycc_$x a sidecar was written: [$(leaves "$H")]"
    echo "$OH" | grep -q "compiles for $x-linux too, and its compiler is missing .* sidecar NOT written: .*tools/cycc_$x\$" \
        || fail "axis h: the refusal does not name $x-linux and cycc_$x: $(echo "$OH" | grep -i error | sed -n 1,3p)"
done

# ── axis i ───────────────────────────────────────────────────────────────────────────
P=$(mkproj i '#ifdef CYRIUS_ARCH_RISCV64
include "lib/no_such_leaf_rv_zz.cyr"
#endif
fn agp_i(x): i64 { return x + 1; }')
sed 's/agp_i/agp_p1/' "$P/src/lib.cyr" > "$P/src/p1.cyr"
printf '\n[lib.p1]\nmodules = ["src/p1.cyr"]\n' >> "$P/cyrius.cyml"
rc=0; OI=$(run_distlib "$P" --all) || rc=$?
[ "$rc" -eq 0 ] || fail "axis i: distlib --all exited $rc: $(echo "$OI" | grep -i error | sed -n 1,3p)"
for b in agp agp-p1; do
    n=$(echo "$OI" | grep -c "^warn: distlib: dist/$b\.cyr: .*does not compile for riscv64-linux " || true)
    [ "$n" = 1 ] || fail "axis i: --all warns of dist/$b.cyr $n times, not once: $(echo "$OI" | grep '^warn' | cut -c1-120)"
done
[ -f "$P/dist/agp.cyr" ] && [ ! -e "$P/dist/agp.deps" ] || fail "axis i premise: dist/agp.cyr is a bundle with no sidecar, for it needs no leaf: $(ls "$P/dist" | tr '\n' ' ')"
rc=0; OK=$(run_distlib "$P" --check) || rc=$?
[ "$rc" -eq 0 ] && echo "$OK" | grep -q '^warn: distlib: dist/agp\.cyr: .*does not compile for riscv64-linux ' \
    || fail "axis i: --check exited $rc, or does not warn: $(echo "$OK" | sed -n 1,4p)"
bad=$(printf '%s\n%s\n' "$OI" "$OK" | grep '^warn: distlib: .*sidecar is written' | sed -n 1p || true)
[ -z "$bad" ] || fail "axis i: the warning says that a sidecar is written, and dist/ has none: $bad"

echo "PASS: distlib_sidecar_agnos_target (agnos and riscv64 Linux are verify targets; an in-unit declarer that failed is not the owner; a hard failure on one of those two alone is one warning a bundle, on any other a refusal; a missing compiler refuses by name)"
exit 0
