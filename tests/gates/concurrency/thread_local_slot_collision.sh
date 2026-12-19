#!/bin/sh
# v6.4.65: sigil + patra were migrated OFF hardcoded thread-local slots onto
# cyrius's slot ALLOCATOR (thread_local_alloc). This gate replaces the v6.3.25
# "pin sigil to slot 8" check: the collision class that produced the
# RECORD_LAYER_FAILURE (a patra query clobbering sigil's crypto bank because both
# squatted overlapping hardcoded slots) is now closed STRUCTURALLY. Allocated
# slots are always >= 16 and handed out monotonically, so they can never alias
# each other or the frozen 0-15 app/legacy range. This gate guards against a
# regression that re-introduces a hardcoded low-integer slot.
# See docs/development/issues/archived/2026-07-01-thread-local-slot-namespace-no-allocator.md
#
#   1  the allocator, run: its first three slots are 16 or higher, each its own
#   2  every slot a lib module reads or writes (thread_local_get / _set) is a global that starts
#      at `0 - 1` and takes its number from thread_local_alloc(); a literal slot is RED. Read from
#      code, comments dropped. lib/thread_local.cyr (the definer) and lib/thread_agnos.cyr (it
#      saves and clears every slot by number) are the two that name slots themselves.
#   F  the floor: 11 slots in 3 modules (sigil 1, patra 9, sandhi 1)
#
# 6.7.22 (test-suite pass D) — it read ONE of patra's nine slots, not sandhi's, and no call: patra's
# TLS_PR pinned to 1, a literal slot at a call, and an allocator that hands one slot out twice, the
# collision itself, all passed.
# The mutants: the base back in the frozen range, one slot for every caller, one of patra's pinned,
# sigil's claim gone with its comments left, and a literal at the call. CHANGELOG [6.7.22]
# mutant: base_in_frozen_range lib/thread_local.cyr - "var _tlocal_next_slot = 16;" => "var _tlocal_next_slot = 8;" -> "1 the allocator"
# mutant: one_slot_for_all lib/thread_local.cyr thread_local_alloc "atomic_cas(&_tlocal_next_slot, s, s + 1)" => "atomic_cas(&_tlocal_next_slot, s, s)" -> "1 the allocator"
# mutant: patra_slot_pinned lib/patra.cyr - "var TLS_PR = 0 - 1;" => "var TLS_PR = 1;" -> "2 lib/patra.cyr: TLS_PR"
# mutant: sigil_claim_gone lib/sigil.cyr _sigil_ensure_slot "s = thread_local_alloc();" => "s = 8;" -> "2 lib/sigil.cyr: _SIGIL_TLS_SLOT"
# mutant: literal_at_the_call lib/patra.cyr _lexerr "thread_local_get(TLS_LEXERR)" => "thread_local_get(3)" -> "2 lib/patra.cyr: a literal slot"
set -u
NAME=thread_local_slot_collision
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT" || { echo "FAIL: $NAME: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $NAME: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# ── 1: the allocator's own answers ───────────────────────────────────────────────────────
cat > "$T/alloc.cyr" <<'CYR'
include "lib/thread_local.cyr"
fn main(): i64 {
    var a = thread_local_alloc();
    var b = thread_local_alloc();
    var c = thread_local_alloc();
    if (a < 16 || b < 16 || c < 16) { return 1; }
    if (a == b || b == c || a == c) { return 2; }
    return 42;
}
var e = main();
syscall(60, e);
CYR
rc=0; "$CC" < "$T/alloc.cyr" > "$T/alloc" 2> "$T/alloc.err" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$T/alloc" ]; then bad "1 the allocator's probe did not compile (rc $rc)"
else
    chmod +x "$T/alloc"; rc=0; timeout 60 "$T/alloc" || rc=$?
    if [ "$rc" -eq 42 ]; then ok "1 the allocator hands out slots from 16 up, each once"
    else bad "1 the allocator: exit $rc (1 = a slot in the frozen 0-15 range, 2 = one slot handed out twice)"; fi
fi

# ── 2: every slot a module uses ──────────────────────────────────────────────────────────
for f in lib/*.cyr; do
    case "$f" in lib/thread_local.cyr|lib/thread_agnos.cyr) continue ;; esac
    grep -q 'thread_local_[gs]et(' "$f" || continue
    awk -v f="$f" '
        { sub(/#.*/, "") }
        /^var [A-Za-z0-9_]+ = / { def[$2] = $0; next }
        # a local that holds a slot, or the claim on its way to one
        /^[ \t]+var [A-Za-z0-9_]+ = [A-Za-z0-9_]+;/ { t = $4; sub(/;.*/, "", t); from[$2] = t }
        /^[ \t]+[A-Za-z0-9_]+ = thread_local_alloc\(\);/ { got[$1] = 1 }
        match($0, /atomic_store\(&[A-Za-z0-9_]+, [A-Za-z0-9_]+\)/) {
            split(substr($0, RSTART + 14, RLENGTH - 15), p, ", "); put[p[1]] = p[2]
        }
        {
            s = $0
            while (match(s, /thread_local_[gs]et\([^,)]*/)) {
                use[substr(s, RSTART + 17, RLENGTH - 17)] = 1
                s = substr(s, RSTART + RLENGTH)
            }
        }
        END {
            for (u in use) {
                if (u !~ /^[A-Za-z_][A-Za-z0-9_]*$/) { print "BAD a literal slot, or an expression: " u; continue }
                g = (u in def) ? u : from[u]
                if (g in seen) { continue }
                seen[g] = 1
                if (!(g in def)) { print "BAD " u " names no global of this file"; continue }
                if (def[g] !~ /^var [A-Za-z0-9_]+ = 0 - 1;/) { print "BAD " g " does not start unclaimed: " def[g]; continue }
                if (!(g in got) && !((g in put) && (put[g] in got))) { print "BAD " g " never takes its number from thread_local_alloc()"; continue }
                print "OK " g
            }
        }' "$f" | LC_ALL=C sort > "$T/slots"
    while read -r v rest; do
        if [ "$v" = OK ]; then echo "$f $rest" >> "$T/held"; else bad "2 $f: $rest"; fi
    done < "$T/slots"
done
touch "$T/held"
n=$(grep -c . "$T/held" || true); m=$(cut -d' ' -f1 "$T/held" | sort -u | grep -c . || true)
[ "$GATE_FAILS" -gt 0 ] || ok "2 $n slots in $m modules, each claimed from the allocator"
if [ "$n" -lt 11 ] || [ "$m" -lt 3 ]; then bad "F only $n claimed slots in $m modules (floor 11 in 3: sigil, patra, sandhi)"; fi

if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $NAME — $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $NAME — every thread-local slot in lib/ is claimed from the allocator (>= 16, each its own); v6.3.25 collision class closed structurally (v6.4.65)"
exit 0
