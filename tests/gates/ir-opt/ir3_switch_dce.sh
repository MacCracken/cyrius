#!/bin/sh
# Gate: an IR_RAW_EMIT marker only shields raw bytes until the NEXT RECORDED node.
#
# THE BUG (v6.5.5). `ESWITCH_DISPATCH_PRE` (src/backend/x86/emit.cyr) emits the switch
# range-check prelude. It recorded ONE `_IR_REC0(S, IR_RAW_EMIT)` at the top and then:
#
#     EPUSHR; EMOVI; EMOVCA; EPOPR      <- these RECORD four IR nodes
#     E3(S, 0xC82948)   # sub rax, rcx  <- RAW bytes, NO node of its own
#     EPUSHR; EMOVI; EMOVCA; EPOPR      <- four more recorded nodes
#     E3(S, 0xC83948)   # cmp rax, rcx  <- RAW bytes, NO node of its own
#
# The four recorded nodes sit BETWEEN the marker and the raw bytes, so the marker no
# longer covers them. DCE therefore could not see that `sub`/`cmp` READ RCX. Scanning the
# BB backward it found the first `MOV_CA`'s rcx "dead" — overwritten by the second
# `MOV_CA` — and eliminated it, leaving `sub rax, rcx` reading a stale rcx. A switch then
# dispatched on the wrong value and silently took the wrong arm.
#
# HOW IT PRESENTED, and why the filed diagnosis pointed elsewhere: cyrius-doom's
# `player_try_fire` is a `switch`, and it returned 0 where it should return 1. The filing
# bisected with `CYRIUS_LASE_OFF=1` and concluded "the LASE apply pass". That knob is not
# LASE-specific — `ir_apply_lase` is the ONLY NOP-filler and it applies IR_ELIMINATED marks
# from THREE passes (ir_lase, DCE, dead-store), so turning it off disables all three. The
# real culprit is DCE; `CYRIUS_DCE_CAP=0` fixes doom while `CYRIUS_DSE_CAP=0` does not.
#
# The fix re-arms the marker before each raw emit. Markers emit NO bytes, so DEFAULT
# codegen is byte-identical — which is also why the default corpus could never catch this.
#
# Sibling `ESWITCH_DISPATCH_TABLE` is correct as written precisely because no recorded node
# intervenes between its marker and its raw emits. That asymmetry is the rule this gate pins.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: ir3_switch_dce: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: ir3_switch_dce: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

# ── AXIS 1: the minimal repro. A table-dispatched switch whose taken arm reads a global.
# Mutation-proven: on the 6.5.4 binary this exits 0 under CYRIUS_IR=3 and 1 by default.
cat > "$D/sw.cyr" <<'EOF'
var g_ammo = 3;
fn try_fire(w): i64 {
    switch (w) {
        case 1: { return 1; }
        case 6: { return 1; }
        case 2: {
            if (g_ammo <= 0) { return 0; }
            g_ammo -= 1;
            return 1;
        }
        case 3: { return 1; }
        case 4: { return 1; }
        case 5: { return 1; }
        case 7: { return 1; }
    }
    return 0;
}
var r = try_fire(2);
EOF
run() { cat "$D/sw.cyr" | env $1 "$CC" > "$D/s.bin" 2>/dev/null; chmod +x "$D/s.bin" 2>/dev/null; "$D/s.bin" >/dev/null 2>&1; echo $?; }
echo "axis 1 — switch dispatch agrees between default and IR=3 (1 = correct, 0 = wrong arm):"
check "default mode" 1 "$(run CYRIUS_X=0)"
check "CYRIUS_IR=3"  1 "$(run CYRIUS_IR=3)"

# ── AXIS 2: the corpus test this closes. `switch_dispatch` was one of the EIGHT residual
# default-vs-IR=3 exit mismatches the v6.5.2 gate recorded; it exited 18 under IR=3.
echo "axis 2 — tests/tcyr/codegen/switch_dispatch.tcyr under CYRIUS_IR=3 (want 0, was 18):"
CYRIUS_IR=3 "$CC" < tests/tcyr/codegen/switch_dispatch.tcyr > "$D/sd" 2>/dev/null || true
chmod +x "$D/sd" 2>/dev/null
# 6.7.22: an empty output runs as an empty shell script and exits 0, the answer wanted here.
rc=0
if [ -s "$D/sd" ]; then timeout 60 "$D/sd" >/dev/null 2>&1 || rc=$?; else rc="no program (the compile was refused)"; fi
check "switch_dispatch" 0 "$rc"

# ── AXIS 3: structural. Every raw byte emit inside ESWITCH_DISPATCH_PRE must be immediately
# preceded by a marker. This is the invariant, not the instance — it fails if someone adds a
# third raw emit without re-arming, which no behavioural test would catch until a consumer
# miscompiled. Each `E3(S, 0x...)`-style line in the fn body must follow a
# `_IR_REC0(S, IR_RAW_EMIT)` line (comment lines between them skipped).
# 6.7.20: the prelude's `sub` / `cmp` go through ESUBR / ECMPR, which record IR_SUB / IR_CMP nodes of
# their own, so no raw emit is left. The axis counted markers against raw emits with `grep -c`: its
# zero count stopped the gate under bash -eo pipefail (grep -c exits 1 there), and with one marker
# left at the top a first raw emit added unmarked passed the count. It now checks each raw emit's
# own marker, awk reading the body from a file. Mutations (6.7.20, a scratch root): 6.7.19's prelude
# with its second re-arm dropped, and this prelude with one unmarked `E3` added -> RED here, each "got 1"
# (the count passed both). CHANGELOG [6.7.20]
echo "axis 3 — ESWITCH_DISPATCH_PRE re-arms the marker before every raw emit:"
awk '/^fn ESWITCH_DISPATCH_PRE/,/^}/' src/backend/x86/emit.cyr > "$D/pre.body"
if [ -s "$D/pre.body" ]; then
    set -- $(awk '/^[[:space:]]*#/ { next }
        /^[[:space:]]*E[0-9]\(S, 0x/ { raw++; if (prev !~ /_IR_REC0\(S, IR_RAW_EMIT\)/) bare++ }
        { prev = $0 }
        END { print raw + 0, bare + 0 }' "$D/pre.body")
    check "raw emits without their own marker ($1 raw emits)" 0 "$2"
else
    check "ESWITCH_DISPATCH_PRE found in src/backend/x86/emit.cyr" "yes" "no"
fi

# ── AXIS 4: default builds are deterministic: the same source twice, the same bytes. Until 6.7.22 the
# row was titled "default codegen must be untouched" (byte-identical to a build from before the fix),
# which two builds by one compiler cannot show, and two compiles that emitted nothing compared equal:
# an empty output is a red row now. CHANGELOG [6.7.22]
echo "axis 4 — two default (non-IR) builds of one source are byte-identical:"
n_ok=0; n_bad=0
for f in tests/tcyr/codegen/switch_dispatch.tcyr tests/tcyr/stdlib/vec_sort.tcyr programs/cyrfmt.cyr; do
    "$CC" < "$f" > "$D/o1" 2>/dev/null || true
    "$CC" < "$f" > "$D/o2" 2>/dev/null || true
    if [ -s "$D/o1" ] && cmp -s "$D/o1" "$D/o2"; then n_ok=$((n_ok + 1)); else n_bad=$((n_bad + 1)); fi
done
check "deterministic default builds (empty or different outputs)" 0 "$n_bad"

# ── RESIDUAL: NONE. This block printed seven default-vs-IR=3 mismatches until 6.7.22; all closed by
# v6.5.34 (ir3_fold_jump_span.sh's note; the seven re-run at 6.7.22: same exit, same output). The whole
# corpus is compared by ir3_substrate_correctness.sh axis 5, on request only (CYRIUS_IR3_FULL=1).

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: ir3-switch-dce — raw emits are marker-covered; switch dispatch is IR=3-correct"
    exit 0
fi
echo "FAIL: ir3-switch-dce — $fails assertion(s) failed"
exit 1
