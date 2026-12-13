#!/bin/sh
# nop_fills_compacted.sh — 6.7.20: the in-place NOP fills of DSE, LASE and the inline-param copy harvest are deleted
# by the per-fn compactor, not executed.
#
# WHY. DSE_PASS (a store overwritten before it is read), both LASE arms (`_fn_lase`: a reload of the value just stored,
# integer and 128-bit SIMD) and `_prov_harvest` (an inline SIMD parameter copy nothing reads) delete an instruction by
# overwriting it with 0x90 in place. Their comments said the compactor collected the runs afterwards, but none of them
# wrote the compactor's run table, so every fill stayed in the program and ran: 4,831 single-byte NOPs in 82 of the
# corpus's binaries at 6.7.19 (7 or 8 per LASE hit, 7 per dead store, 16 or more per dead SIMD copy). Each fill is now
# noted and appended to the run table (`_nopf_note` / `_nopf_flush`, parse/fn/body_pass.cyr) in a fn the register
# picker works on. Measured after: 745 NOP bytes in 12 binaries, every one in a fn holding a closure literal or a
# generic instance (the compactor's excluded fns) or outside any fn.
#
# ROWS. (1) The probe — a SIMD chain through a non-inline value-form fn (SIMD LASE and both inline-param harvest
# slots), a dead store (DSE), and a store-then-return (integer LASE, under CYRIUS_RELOADELIM=0, which leaves the reload
# to LASE) — built by the compiler from src/, default and CYRIUS_RELOADELIM=0: each exits 0 (every value right) and
# holds no single-byte NOP. (2) The control: the same dead store and reload in fns that hold a closure literal, which
# the compactor never runs on — their fills must still be there (default 7, RELOADELIM=0 21), or the probe's shapes no
# longer reach the passes and row (1) proves nothing. GNU objdump reads both rows: FAIL by name without it.
# Rows (2026-12-12): the 6.7.20 tree -> PASS; mutations, each one note or the flush removed from a scratch copy:
# no `_nopf_flush` -> RED (159 NOPs default, 509 RELOADELIM=0); the int LASE note -> RED (350, RELOADELIM=0); the SIMD
# LASE note -> 88; the DSE note -> 7; either harvest slot's note -> 32. The 6.7.19 compiler -> 159 / 509, RED.
# CHANGELOG [6.7.20]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: nop_fills_compacted: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: nop_fills_compacted: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
command -v objdump >/dev/null 2>&1 || { echo "FAIL: nop_fills_compacted: objdump is not installed - the NOPs cannot be counted"; exit 1; }
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: nop_fills_compacted: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: nop_fills_compacted: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"

cat > "$T/nf.cyr" <<'EOF'
include "lib/simd.cyr"
include "lib/syscalls.cyr"
fn plain_add(a: f32v4, b: f32v4): f32v4 {
    var r: f32v4;
    f32v_add(&r, &a, &b, 4);
    return r;
}
fn chain(): i64 {
    var x: f32v4 = f32v4_make(0x3F800000, 0x3F800000, 0x3F800000, 0x3F800000);
    var y: f32v4 = f32v4_make(0x40000000, 0x40000000, 0x40000000, 0x40000000);
    var c1: f32v4 = plain_add(x, y);
    var c2: f32v4 = plain_add(c1, y);
    return f32v4_lane0(&c2);
}
fn dse(x): i64 {
    var a = 5;
    a = 7;
    return a + x;
}
fn lase(x): i64 {
    var r = x + 2;
    return r;
}
var ok = 0;
if (chain() == 0x40A00000) { ok = ok + 1; }
if (dse(1) == 8) { ok = ok + 1; }
if (lase(3) == 5) { ok = ok + 1; }
syscall(60, 3 - ok);
EOF
cat > "$T/nfc.cyr" <<'EOF'
fn dse_cl(x): i64 {
    var cl = |y| y + 1;
    var a = 5;
    a = 7;
    return a + x;
}
fn lase_cl(x): i64 {
    var cl = |y| y + 1;
    var r = x + 2;
    return r;
}
var ok = 0;
if (dse_cl(1) == 8) { ok = ok + 1; }
if (lase_cl(3) == 5) { ok = ok + 1; }
syscall(60, 2 - ok);
EOF
# nops <src> <RELOADELIM>: build and run it; "<exit> <single-byte NOP count>" into $T/res (a FAIL line and status 1
# when it cannot be measured — called in the main shell, so its FAIL is not swallowed by a command substitution)
nops() {
    CYRIUS_RELOADELIM=$2 "$T/cc" < "$1" > "$T/p" 2> "$T/p.err" && [ -s "$T/p" ] \
        || { echo "FAIL: nop_fills_compacted: $(basename "$1") does not compile (RELOADELIM=$2)"; sed -n 1,3p "$T/p.err"; return 1; }
    chmod +x "$T/p"
    e=0; "$T/p" || e=$?
    objdump -d --no-show-raw-insn "$T/p" > "$T/p.dis" 2>/dev/null || true
    ni=$(grep -cE '^ +[0-9a-f]+:' "$T/p.dis" || true)
    [ "${ni:-0}" -ge 50 ] || { echo "FAIL: nop_fills_compacted: objdump read ${ni:-0} instructions from $(basename "$1")"; return 1; }
    echo "$e $(grep -cP '\tnop\s*$' "$T/p.dis" || true)" > "$T/res"
}
for m in 1 0; do
    nops "$T/nf.cyr" $m || exit 1
    set -- $(cat "$T/res")
    [ "$1" = 0 ] || { echo "FAIL: nop_fills_compacted: the probe exits $1 (RELOADELIM=$m) — a compacted fill took live code with it"; exit 1; }
    [ "$2" = 0 ] || { echo "FAIL: nop_fills_compacted: the probe holds $2 single-byte NOPs (RELOADELIM=$m) — a fill was left to execute"; exit 1; }
done
nops "$T/nfc.cyr" 1 || exit 1
set -- $(cat "$T/res"); C1=$2
[ "$1" = 0 ] || { echo "FAIL: nop_fills_compacted: the control exits $1"; exit 1; }
nops "$T/nfc.cyr" 0 || exit 1
set -- $(cat "$T/res"); C0=$2
[ "$1" = 0 ] || { echo "FAIL: nop_fills_compacted: the control exits $1 (RELOADELIM=0)"; exit 1; }
if [ "$C1" -lt 7 ] || [ "$C0" -lt 21 ]; then
    echo "FAIL: nop_fills_compacted: the control holds $C1 / $C0 NOPs, want 7 / 21 — the probe's shapes no longer reach DSE / LASE"
    exit 1
fi
echo "PASS: nop_fills_compacted (DSE, both LASE arms and the inline-param harvest: 0 NOPs left in the probe, default and RELOADELIM=0; the closure-hosting control keeps $C1 / $C0)"
exit 0
