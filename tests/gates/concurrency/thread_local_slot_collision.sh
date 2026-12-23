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
#      at `0 - 1` and takes its number from thread_local_alloc(); a literal slot is RED, and so is
#      one that arrives through a local, an assignment, a helper fn's answer or another global.
#      Read from code, comments dropped. lib/thread_local.cyr (the definer) and lib/thread_agnos.cyr
#      (it saves and clears every slot by number) are the two that name slots themselves.
#   F  the floor: 16 slots in 3 modules (sigil 1, patra 14, sandhi 1; patra had 9 until 1.17.5, 13 there, 6.8.1). It is
#      the exact count: a refold that claims more raises it, or a slot can leave the reading unseen
#
# 6.7.22 (test-suite pass D) — it read ONE of patra's nine slots, not sandhi's, and no call: patra's
# TLS_PR pinned to 1, a literal slot at a call, and an allocator that hands one slot out twice, the
# collision itself, all passed.
# The mutants: the base back in the frozen range, one slot for every caller, one of patra's pinned,
# sigil's claim gone with its comments left, a literal at the call; and, on the way to it, in a local,
# in a local's second assignment, in a helper's answer, in a global after its claim, and one slot
# under two names. CHANGELOG [6.7.22]
# mutant: base_in_frozen_range lib/thread_local.cyr - "var _tlocal_next_slot = 16;" => "var _tlocal_next_slot = 8;" -> "1 the allocator"
# mutant: one_slot_for_all lib/thread_local.cyr thread_local_alloc "atomic_cas(&_tlocal_next_slot, s, s + 1)" => "atomic_cas(&_tlocal_next_slot, s, s)" -> "1 the allocator"
# mutant: patra_slot_pinned lib/patra.cyr - "var TLS_PR = 0 - 1;" => "var TLS_PR = 1;" -> "2 lib/patra.cyr: TLS_PR"
# mutant: sigil_claim_gone lib/sigil.cyr _sigil_ensure_slot "s = thread_local_alloc();" => "s = 8;" -> "2 lib/sigil.cyr: _SIGIL_TLS_SLOT"
# mutant: literal_at_the_call lib/patra.cyr _lexerr "thread_local_get(TLS_LEXERR)" => "thread_local_get(3)" -> "2 lib/patra.cyr: a literal slot"
# mutant: literal_in_a_local lib/sigil.cyr - "var _SIGIL_TLS_SLOT = 0 - 1;" => "var _SIGIL_TLS_SLOT = 0 - 1;\nfn _mu_ls(): i64 {\n    var slot = 3;\n    return thread_local_get(slot);\n}" -> "2 lib/sigil.cyr: a literal slot, or an expression: 3"
# mutant: literal_reassigned lib/sigil.cyr _sigil_slot_get "if (slot < 0) { return 0; }" => "if (slot < 0) { slot = 3; }" -> "2 lib/sigil.cyr: a literal slot, or an expression: 3"
# mutant: literal_from_a_helper lib/sigil.cyr _sigil_ensure_slot "if (s != (0 - 1)) { return s; }" => "if (s != (0 - 1)) { return 9; }" -> "2 lib/sigil.cyr: a literal slot, or an expression: 9"
# mutant: literal_after_the_claim lib/patra.cyr - "TLS_WFAIL = thread_local_alloc();" => "TLS_WFAIL = thread_local_alloc();\n        TLS_PR = 1;" -> "2 lib/patra.cyr: TLS_PR can hold a literal slot"
# mutant: one_slot_two_names lib/patra.cyr - "TLS_PR = thread_local_alloc();" => "TLS_PR = TLS_TOKS;" -> "2 lib/patra.cyr: TLS_PR can hold the slot of TLS_TOKS"
# mutant: slot_out_of_the_reading lib/patra.cyr - "return thread_local_get(TLS_FREED);\n}\n\nfn _pt_freed_set(num): i64 {\n    if (TLS_FREED < 0) { _patra_tls_ensure(); }\n    thread_local_set(TLS_FREED, num);" => "return 0;\n}\n\nfn _pt_freed_set(num): i64 {" -> "F only 15 claimed slots"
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
    awk '
        # Every value a slot can take, followed to where it comes from: a local through each assignment of its fn,
        # a fn through each `return`, a global through each store of the file.
        function put(k, v) { val[k, ++n[k]] = v; at[k, n[k]] = cur }
        # `e`, read in fn `sc`, for the global `own` ("" = for a call): "" when it is the allocator`s, negative (no
        # slot) or a global slot; else why not. `took` counts the claims met, `reach` lists the globals.
        function walk(sc, e, own,    k, i, r) {
            if (e == "thread_local_alloc()") { took++; return "" }
            if (e ~ /^\(?0 - [0-9]+\)?$/) { return "" }
            if (e ~ /^atomic_load\(&[A-Za-z0-9_]+\)$/) { gsub(/^atomic_load\(&|\)$/, "", e) }
            if (e ~ /^[A-Za-z_][A-Za-z0-9_]*\(\)$/) { k = "ret " substr(e, 1, length(e) - 2); if (!(k in n)) { return e " is no fn of this file" } }
            else if (e !~ /^[A-Za-z_][A-Za-z0-9_]*$/) { return "a literal slot, or an expression: " e }
            else if ((sc "." e) in loc) { k = sc "." e }
            else if (!(e in def)) { return e " names no global of this file" }
            else if (e == own) { return "" }
            else if (own != "") { return "the slot of " e }
            else { reach[e] = 1; return "" }
            if (k in met) { return "" }
            met[k] = 1
            for (i = 1; i <= n[k]; i++) { r = walk(at[k, i], val[k, i], own); if (r != "") { return r } }
            return ""
        }
        { sub(/#.*/, "") }
        /^(public |pub |private )?var [A-Za-z0-9_]+ = / { x = $0; sub(/^.*var /, "", x); g = x; sub(/ = .*/, "", g); def[g] = x; next }
        /^[ \t]*(public |pub |private )?fn / { cur = $0; sub(/[(<].*/, "", cur); sub(/.*fn /, "", cur) }
        {
            m = split($0, st, /[;{}]/)
            for (i = 1; i <= m; i++) {
                x = st[i]; gsub(/^[ \t]+|[ \t]+$/, "", x)
                if (x ~ /^(var |const )?[A-Za-z_][A-Za-z0-9_]*(: *[^=]*)? [-+*\/%&|^<>]*= /) {
                    nm = x; is = sub(/^(var|const) /, "", nm); v = nm; sub(/[^A-Za-z0-9_].*/, "", nm)
                    if (v !~ /[-+*\/%&|^<>]= /) { sub(/^[^=]*= /, "", v) }
                    if (is) { loc[cur "." nm] = 1 }
                    put(cur "." nm, v); put("= " nm, v)
                } else if (x ~ /^return /) { v = x; sub(/^return /, "", v); put("ret " cur, v) }
                else if (x ~ /^(atomic_store|store64)\(&[A-Za-z0-9_]+, .*\)$/) {
                    nm = x; sub(/^[a-z0-9_]+\(&/, "", nm); v = nm; sub(/,.*/, "", nm); sub(/^[^,]*, /, "", v); sub(/\)$/, "", v)
                    put("= " nm, v)
                }
            }
            s = $0
            while (match(s, /thread_local_[gs]et\([^,)]*/)) {
                use[cur, substr(s, RSTART + 17, RLENGTH - 17)] = 1
                s = substr(s, RSTART + RLENGTH)
            }
        }
        END {
            for (u in use) {
                split(u, p, SUBSEP); split("", met)
                r = walk(p[1], p[2], ""); if (r != "") { print "BAD " r " (in fn " p[1] ")" }
            }
            for (g in reach) {
                if (def[g] !~ /^[A-Za-z0-9_]+ = 0 - 1;/) { print "BAD " g " does not start unclaimed: var " def[g]; continue }
                split("", met); took = 0; r = ""; k = "= " g
                for (i = 1; i <= n[k] && r == ""; i++) { if (!((at[k, i] "." g) in loc)) { r = walk(at[k, i], val[k, i], g) } }
                if (r != "") { print "BAD " g " can hold " r; continue }
                if (took == 0) { print "BAD " g " never takes its number from thread_local_alloc()"; continue }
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
if [ "$n" -lt 16 ] || [ "$m" -lt 3 ]; then bad "F only $n claimed slots in $m modules (floor 16 in 3: sigil, patra, sandhi)"; fi

if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $NAME — $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $NAME — every thread-local slot in lib/ is claimed from the allocator (>= 16, each its own); v6.3.25 collision class closed structurally (v6.4.65)"
exit 0
