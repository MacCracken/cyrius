#!/bin/sh
# hidden_temp_census.sh — 6.6.5. A CENSUS, so the next hidden global cannot slip back in.
#
# ⛔ WHY A CENSUS AND NOT JUST A BEHAVIOUR TEST. The defect was not one bad lowering, it was a
# HABIT: five constructs (`switch`, `match`, both `?` desugars, `for ... in`) each open-coded
# the same four lines — `GVCNT`, two `S64` writes, `SVCNT` — to get a scratch word, and each
# passed name offset 0 because "it has no name". Name offset 0 is the FIRST LEXED WORD of the
# program, and FINDVAR is a flat last-match table, so every one of them was reachable as an
# ordinary identifier; they were also shared across recursion, threads and files. A behaviour
# test pins the five that exist. This pins the SHAPE, so the sixth is caught at the source.
#
# ⛔ AND "THE SHAPE" MEANT ONLY NAME 0 UNTIL REVIEW ROUND 2. Axes 1 and 2 pin the NAME; the
# defect this bite actually repaired was a global registered with a REAL NAME from inside a fn
# (`PARSE_STRUCT_INIT` running with GINFN == 1), which neither of them can see — 12 of the 13
# live `_varn_base` sites were outside their scan. Axis 5 attributes every global registration
# to its enclosing fn and pins that table. A census that only counts one column is not a census.
#
# ⛔ AXIS 3 WAS A FLOOR AND THE FLOOR WAS BELOW THE FLOOR. It read `[ "$uses" -lt 9 ]` against
# ELEVEN live `_HTEMP` call sites, so deleting one — the exact mutant its own ledger claimed
# to have measured — left 10 and the gate printed `ok` and exited 0. A tolerance wider than
# the defect is not a gate. Axis 3 now counts PER LOWERING (each construct's own fn must keep
# its scratch slots) and asserts the exact total, so losing any one call site is named, not
# absorbed. Found by the 6.6.5 bite-4 review. The per-construct table below is the spec: a
# NEW lowering that needs a scratch word adds a row, and that is the point of a census.
#
# ⚠ ANTI-VACUOUS ON EVERY AXIS. A grep that matches nothing reports nothing wrong and would
# PASS; each axis therefore asserts a positive floor on what it scanned before it judges.
#
# MUTATION LEDGER (each applied to this tree and measured):
#   * restore one open-coded `S64(_varn_base + x * 8, 0);` hidden global -> axis 1 names it.
#   * restore a frame slot registered with name 0                        -> axis 2 names it.
#   * delete ONE `_HTEMP` call from PARSE_SWITCH (parse/switch.cyr)        -> axis 3 FAILs,
#     naming `PARSE_SWITCH want 1 got 0` and the total 11 -> 10. (Re-measured this round;
#     the same mutant left the previous floor-of-9 form GREEN.)
#   * delete one of PARSE_FOR's four                                     -> axis 3 FAILs on
#     `PARSE_FOR want 4 got 3`.
#   * re-add a `S64(_varn_base + vc * 8, noff);` inside a NEW helper fn  -> axis 5 names the
#     fn and the total (the shape the bite actually repaired: a real NAME, registered in a fn).
#   * write axis 1's shape without spaces, `S64(_varn_base + zz*8, 0);`  -> axis 1 names it.
#     ⛔ Before review round 2 this spelling PASSED — the regex spelled its spaces literally,
#     and the un-spaced style already exists in parse/fn/ / util.cyr / parse.cyr with
#     nothing enforcing cyrfmt over src/. A gate defeated by whitespace is not a gate.
#   * write axis 2's name as `0 - 0` instead of `0`                      -> axis 2 names it.
#     (Same round, same cause.)
#   * 6.7.20: `SLNAME(S, t, 0);` for a callee temp (parse/expr/callee.cyr)  -> axis 2 names it.
#   * 6.7.20: one raw `S64(S + 0x5D9D000 + t * 8, 0 - 1);` back in callee.cyr, and the closure restore's names as
#     `_wcopy(S + 0x5D9D000, buf, n * 8);` again                           -> axis 2b names each with its fn.
#   * 6.7.20 pdecl review: callee.cyr's `SLNAME(S, t, 0 - 1);` as `var nt = S + 0x5D9D000; store64(nt + t * 8,
#     0 - 1);` (an alias), and as `S64(0x5D9D000 + S + t * 8, 0 - 1);` (operands reordered) -> axis 2b names each
#     (the write-shape scan before it passed both).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
SRC="src/frontend src/common src/backend"
fail=0

# ── axis 1 — no construct registers a GLOBAL slot under name offset 0 ─────────────────────
# The legal sites are `_HTEMP`'s own top-level arm in src/frontend/parse/switch.cyr, which marks the slot
# dead so FINDVAR skips it, and (6.7.8, the checked dyn) `_dyn_vt_reg` in parse/types/dyn.cyr — a trait
# object's VTABLE, marked dead the same way and program-wide by design: every forming site, in every
# call, thread and file, stores the same fn addresses into it. And (6.7.10, P5-B) `_cov_greg` in
# parse/cov.cyr — the execution-coverage mode's counter band and fn map, marked dead the same way and
# program-wide by design (one counter per fn for the whole process). Anything else is a hidden global
# with a real name.
scanned=$(grep -rn 'S64(_varn_base' $SRC | wc -l)
if [ "$scanned" -lt 10 ]; then
    echo "FAIL hidden_temp_census axis 1: only $scanned '_varn_base' registrations found — the scan is broken, not the tree"
    exit 1
fi
# ⚠ WHITESPACE-TOLERANT, and it has to be: the first cut spelled the spaces literally, so
# `S64(_varn_base + zz*8, 0);` — a spelling that ALREADY EXISTS elsewhere in src/ and that
# nothing enforces cyrfmt over — walked straight past it and the gate printed ok. Found by
# review round 2. `0 - 0` is covered too; an arbitrary zero-valued EXPRESSION is not
# grep-detectable and axis 3 is what pins the behaviour.
bad1=$(grep -rEn 'S64\(_varn_base \+ [A-Za-z_][A-Za-z0-9_]*[[:space:]]*\*[[:space:]]*8,[[:space:]]*0[[:space:]]*(-[[:space:]]*0[[:space:]]*)?\);' $SRC | grep -vE '(_hvi|_dvt|_cvi)[[:space:]]*\*[[:space:]]*8,[[:space:]]*0' || true)
if [ -n "$bad1" ]; then
    echo "FAIL hidden_temp_census axis 1: a global slot is registered under NAME OFFSET 0 (= the first lexed word of the program):"
    echo "$bad1" | sed 's/^/    /'
    echo "    Use _HTEMP(S) / _HTSTORE / _HTLOAD (src/frontend/parse/switch.cyr) — inside a fn it is an"
    echo "    anonymous FRAME slot (per call, per thread); at top level it is marked dead so FINDVAR skips it."
    fail=$((fail+1))
else
    echo "  ok: axis 1 — $scanned global registrations scanned, none under name offset 0 outside _HTEMP"
fi

# ── axis 2 — no FRAME slot is registered under name 0 either ──────────────────────────────
# FINDLOCAL matches any slot whose stored name is `>= 0`, so a frame slot named 0 aliases the
# first lexed word through the LOCAL table. Anonymous frame slots carry -1. Since 6.7.20 every write of a slot's name
# is a SLNAME call (src/frontend/parse/fn/table.cyr), so the census reads those; axis 2b pins that nothing else writes
# the table — FINDLOCAL's name index is kept by SLNAME, and a raw store past it would leave the index naming a slot
# that no longer holds the name (the index answers a lookup without reading every slot). CHANGELOG [6.7.20]
scanned2=$(grep -rEn 'SLNAME\(S,' $SRC | grep -v 'fn SLNAME' | wc -l)
if [ "$scanned2" -lt 20 ]; then
    echo "FAIL hidden_temp_census axis 2: only $scanned2 frame-slot registrations (SLNAME) found — the scan is broken"
    exit 1
fi
bad2=$(grep -rEn 'SLNAME\(S,[^,]*,[[:space:]]*0[[:space:]]*(-[[:space:]]*0[[:space:]]*)?\);' $SRC || true)
if [ -n "$bad2" ]; then
    echo "FAIL hidden_temp_census axis 2: a FRAME slot is registered under NAME 0 (FINDLOCAL matches sn >= 0):"
    echo "$bad2" | sed 's/^/    /'
    echo "    An anonymous frame slot must be written as 0 - 1."
    fail=$((fail+1))
else
    echo "  ok: axis 2 — $scanned2 frame-slot registrations scanned, none named 0"
fi
# axis 2b — the name table (S + 0x5D9D000) is written only inside SLNAME. An ALLOWLIST, not a list of write shapes: a
# scan for `S64( S + 0x5D9D000` / `store64(` / `_wcopy(` .. passed a write through an alias (`var nt = S + 0x5D9D000;
# store64(nt + t * 8, ..)`) or with its operands in another order (the 6.7.20 pdecl review, measured GREEN). Outside
# `fn SLNAME`, every non-comment line of src/ that names the table's address — 0x5D9D000 in either case, or its
# decimal 98160640 — must use EACH occurrence as a read, `load64(S + 0x5D9D000` / `L64(S + 0x5D9D000`, or as the
# closure snapshot's copy-out with the table the SOURCE, `_wcopy(<name>, S + 0x5D9D000,`. Any other occurrence — a
# store, a copy into it, a byte write, an alias a later write goes through — is named with its fn. (An address
# computed from ANOTHER table's base, `S + 0x5DBD000 - 0x20000`, names no constant a grep can see.) CHANGELOG [6.7.20]
ax2b=$(for f in $(find src -name '*.cyr'); do
    awk -v F="$f" '
        FNR == 1 { fn = "top level" }
        /^fn / { fn = $2; sub(/\(.*/, "", fn) }
        /^}/ { fn = "top level" }
        /^[[:space:]]*#/ { next }
        !/0x5[Dd]9[Dd]000|98160640/ { next }
        fn == "SLNAME" { next }
        {
            l = $0
            nr = gsub(/(^|[^A-Za-z0-9_])(load64|L64)\([[:space:]]*S[[:space:]]*\+[[:space:]]*0x5[Dd]9[Dd]000/, " <read>", l)
            nc = gsub(/(^|[^A-Za-z0-9_])_wcopy\([[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*,[[:space:]]*S[[:space:]]*\+[[:space:]]*0x5[Dd]9[Dd]000[[:space:]]*,/, " <copy-out>", l)
            print "R " nr + nc
            if (l ~ /0x5[Dd]9[Dd]000|98160640/) print "W " F ":" FNR " (" fn "): " $0
        }' "$f"
done)
reads2=$(printf '%s\n' "$ax2b" | awk '$1 == "R" { n += $2 } END { print n + 0 }')
raw2=$(printf '%s\n' "$ax2b" | sed -n 's/^W //p')
writers2=$(for f in $(find src -name '*.cyr'); do
    awk '/^fn SLNAME\(/{on=1} on && /store64\(S \+ 0x5D9D000/{n++} on && /^}/{on=0} END{print n+0}' "$f"
done | awk '{s+=$1} END{print s+0}')
if [ "$writers2" -ne 1 ]; then
    echo "FAIL hidden_temp_census axis 2b: SLNAME's own store into the name table not found once ($writers2) — the scan is broken"
    fail=$((fail+1))
elif [ "$reads2" -lt 10 ]; then
    echo "FAIL hidden_temp_census axis 2b: only $reads2 reads of the name table found — the scan is broken"
    fail=$((fail+1))
elif [ -n "$raw2" ]; then
    echo "FAIL hidden_temp_census axis 2b: the local-name table's address is used outside SLNAME other than as a read (FINDLOCAL's index misses a write):"
    echo "$raw2" | sed 's/^/    /'
    echo "    Write a slot's name with SLNAME(S, li, noff); read it as load64(S + 0x5D9D000 + li * 8) / L64(..)."
    fail=$((fail+1))
else
    echo "  ok: axis 2b — the local-name table is written only by SLNAME ($reads2 reads elsewhere, each an allowed spelling)"
fi

# ── axis 3 — the five constructs actually GO THROUGH the helper, each with its own count ──
# Axes 1 and 2 are satisfied by deleting the lowering entirely, so this counts the helper's
# real users — PER ENCLOSING FN, which is what makes losing ONE of them visible. The count is
# attributed by walking `fn <name>` headers, i.e. computed from the source's own structure and
# not from the number this file would like to see.
#   PARSE_SWITCH 1 | PARSE_MATCH 1 | _stmt_qmark 1 (`?` as a statement on a box; moved out
#   of _PARSE_STMT_IMPL at 6.6.12 so `f(..)?;` and `g<T>(..)?;` share ONE copy — parse/stmt.cyr)
#   _term_q 1 (`?` in an expression on a box: a term's first factor, and since 6.7.20 an operator's operand —
#   one copy, out of _PARSE_TERM_IMPL, parse/expr/term.cyr) | _q_split 2 (6.8.8: a `: stack` value's tag and payload, for both) | PARSE_FOR 4 (collection, length, range end,
#   and 6.6.8: the collection loop's hidden INDEX at top level — it was a frame slot there too,
#   into a frame top-level code does not have; inside a fn it stays a frame slot)
#   _gv_target 1 (6.6.6: the dead sink a superseded global initializer stores into; the
#   replay runs at top level, so it is always the dead-global arm)
#   _await_coro_suspend 1 | _await_coro_force 1 | _await_spill 1 (6.6.10: a coroutine `await`
#   keeps its operand, a forced Future's value, and the enclosing expression's pending pushes in
#   coroutine-frame words across the suspend — parse/expr/stamp.cyr)
# 6.6.17: _ptr_park — a `.name` through a `*T` field at TOP LEVEL parks the loaded pointer as a
# dead pointer-mode global (inside a fn it takes a frame temp instead). CHANGELOG [6.6.17]
# 6.7.6 (D2): _w128_tmp — a u128 `+` / `-` result at TOP LEVEL is a dead global resized to 16 bytes
# (inside a fn it takes two frame slots instead; parse/expr/wide.cyr).
# 6.7.7 (B6): _pd_nreorder — an out-of-order named call (`g(c: 3, a: 1)`) holds each argument,
# evaluated as written, until every parameter is pushed in parameter order (parse/fn/call_named.cyr).
# 6.7.7 (call arguments): _sarg_snap — a by-value argument a later argument may write is copied
# where it stands: one word holds its address; at top level the copy itself is a dead global
# resized to the struct (inside a fn it is a frame block, `_agg_temp_t`; parse/fn/call_agg.cyr).
# 6.7.10 (B7-1g): _hl_gtemp — a struct of 8 B or less taken through a handle GLOBAL at TOP LEVEL (an
# argument, an operand, a copy into the object) passes through a dead 8-byte global (inside a fn it is
# a frame temp, `_agg_temp`; parse/decl/handle.cyr).
# 6.7.10 (B7-1b): _hl_pval_ra — a typed pointer or `&s` into a by-value struct parameter of 3 / 5 / 6 / 7 B
# holds the pointer in one word while its struct is copied byte-exact into a temp (a frame slot in a fn,
# a dead global at top level, whose copy is `_hl_gtemp`'s; parse/decl/handle.cyr).
# 6.7.10 (B7 review): _hl_dx_src — a declaration from a dereference `* E` of a `*T` (`(*p)`, `*gp()`, `*w.p`)
# parks E's pointer while the struct is copied through it byte-exact (a frame slot in a fn, a dead global
# for a global's initialiser — the zone replay, or after the first statement; parse/decl/handle.cyr).
# 6.7.10 (decision 11): _dlo_park — a dereference `* E` of a `*S` followed by `+ - * /` parks E's pointer, so
# an operator whose LEFT operand it is takes the struct's address (or its struct, read byte-exact) from it
# (a frame slot in a fn, a dead global at top level; parse/expr/deref.cyr).
# 6.7.10 (decision 6): _hl_psrc_copy — `l = GP` / `l = gp()` / `l = w.p` into a struct value parks the `*T`
# source's pointer while the struct is copied through it byte-exact (a frame slot in a fn, a dead global at
# top level; parse/assign.cyr).
# 6.7.11: _fsc_psrc — `o.s = GP` / `o.s = gp()` / `o.s = w.p` into a struct-typed FIELD parks the `*T` source's
# pointer while the struct is copied through it into the field (a frame slot in a fn, a dead global at top
# level; parse/decl/field.cyr — issues/archived/2026-10-13-struct-field-destination-from-pointer-global-call-or-field.md).
# 6.7.11: _ret_ptr_src — `return GP;` / `return gp();` / `return w.p;` from a fn returning a struct over 8 B parks the
# `*S` value's pointer while the struct is copied through it into a frame temp (parse/fn/ret_agg.cyr —
# issues/archived/2026-10-13-small-struct-return-of-pointer-global-or-call-decision.md).
# 6.7.11: _dst_struct — `*p = v` through a `*S` parks p while the assignment arms copy the struct into what it points
# at (a frame slot in a fn, a dead global at top level; parse/deref_store.cyr — issues/2026-10-11-deref-store-through-struct-
# pointer-decision.md).
# 6.7.12 (D27): _dlo_vec — `rd(*pv)` into a `*V` parameter parks pv, as `_dlo_park` parks a struct's pointer, and
# the argument pushes it (a frame slot in a fn, a dead global at top level; parse/expr/deref.cyr — issues/2026-10-13-
# vector-value-into-pointer-parameter-passes-lane-bits.md).
# 6.7.12: _pe_vtemp — on Win64 a vector-returning call with no receive is given storage its hidden result pointer
# addresses: a frame temp in a fn (`_agg_temp_t`), at top level a dead global resized to the vector; _op_park_top —
# an operator fn returning a vector at top level parks its by-value left operand while that pointer is pushed
# (parse/fn/call_agg.cyr / parse/expr/term.cyr — issues/archived/2026-10-13-pe-discarded-vector-call-result-no-hidden-pointer.md).
# 6.7.13: _ret_addr_field — `return &w.s;` from a fn returning a struct over 8 B is parsed as a pointer value (D3 (b)
# refuses it, once) and parked as `_ret_ptr_src` parks one, so neither return class's own refusal runs beside it; no
# binary follows the error (parse/fn/ret_agg.cyr — issues/archived/2026-10-14-return-address-of-struct-local-decision.md).
# 6.7.14: that park is `_ret_park_copy`, shared with `return &h;` of a handle / `*T` / untyped `self` (D19 (a) refuses
# it, once, `_ret_slot_amp`) — the same one slot (parse/fn/ret_agg.cyr — issues/2026-10-15-return-address-of-handle-or-
# pointer-in-struct-fn.md).
# 6.8.0 (a35): the one park is `_ret_park_h` — `_ret_ptr_src`'s, `_ret_park_copy`'s and `return GL;` / `return GO.s;`'s
# (`_ret_sval`: a global's or a struct-typed field's address) — one slot per return (parse/fn/ret_agg.cyr).
# 6.7.13 (D34 A): _vrcv_demit — `var v: f64v2 = *p;` / `v = *p;` with `p: *V` parks the operand's pointer while the
# vector's 16 / 32 bytes are copied through it into the local (a frame slot: a vector local lives in a fn;
# parse/decl/vector.cyr — issues/archived/2026-10-13-vector-dereference-into-vector-local-decision.md).
# 6.7.14 (D20 (a)): _istr_rax_into — `t = <a Str handle value>` into an inline `Str` (a `: Str` call, a method's result,
# a `Str` field) parks the handle while its 16-byte header is copied through it into t (a frame slot in a fn, a dead
# global at top level; parse/decl/struct_copy.cyr — issues/archived/2026-10-15-str-handle-into-inline-str-stores-one-word.md).
# 6.7.14 (D35 A): `_vrcv_demit`'s park is `_vrcv_dparse`, shared with `return *p;` from a fn returning the vector
# (`_ret_vderef`, parse/fn/call_agg.cyr) — the same one slot per dereference; (D36 A) _dvi_park — an untyped `var v = *p;` with
# `p: *V` parks p as `_dlo_vec` parks an argument's, and the declaration copies the vector through it (a frame slot: an
# untyped vector local lives in a fn; parse/expr/deref.cyr — issues/2026-10-16-vector-dereference-return-and-untyped-
# destinations.md).
# 6.7.17 (D14): _psl_store — a struct value stored into a `*S` SLOT reached through a dereference or a field (`*ppq = r;`,
# `w.pq = r;`) parks the slot's address and its pointee while the assignment arms copy the value into the pointee — two
# slots (a frame slot each in a fn, a dead global each at top level; parse/deref_store.cyr — issues/2026-10-21-struct-and-pointer-
# shapes-beyond-d97-d99-take-a-word.md).
# 6.7.17 (D20): _istr_amp_cap — `*(&t) = v` with t a closure's captured inline `Str` parks `&t` (the environment copy)
# while the statement's arms copy v's header through it (a frame slot of the closure; parse/decl/struct_copy.cyr — issues/archived/2026-10-21-
# str-shapes-beyond-d19-d20-d71-d73.md row 3).
# 6.7.17 (D23 A): _dst_vec — `*pv = v` through a `*V` parks the pointer while `_dvec_rcv` copies the whole vector through
# it (a frame slot in a fn, a dead global at top level; parse/deref_store.cyr — issues/2026-10-21-vector-value-in-a-word-position-
# beyond-d100-d101.md row 1).
# 6.8.8 (agent default b19): _dst_stra — `*p = &u;` through a `*Str` parks p and u's address while the 16-byte header is copied
# from the one to the other (two frame slots in a fn, two dead globals at top level; parse/deref_store.cyr).
# 6.8.9 (the user's Q7): _spi_psrc - the address as an element of a nested struct field, parked while the struct is copied
HT_SPEC="PARSE_SWITCH:1 PARSE_MATCH:1 _stmt_qmark:1 _term_q:1 _q_split:2 PARSE_FOR:4 _gv_target:1 _await_coro_suspend:1 _await_coro_force:1 _await_spill:1 _ptr_park:1 _w128_tmp:1 _pd_nreorder:1 _sarg_snap:2 _hl_gtemp:1 _hl_pval_ra:1 _hl_dx_src:1 _dlo_park:1 _hl_psrc_copy:1 _fsc_psrc:1 _spi_psrc:1 _ret_park_h:1 _dst_struct:1 _dst_stra:2 _dlo_vec:1 _pe_vtemp:1 _op_park_top:1 _vrcv_dparse:1 _dvi_park:1 _istr_rax_into:1 _psl_store:2 _istr_amp_cap:1 _dst_vec:1"
ht_attr=$(for f in $(find src/frontend src/common src/backend -name '*.cyr'); do
    awk '/^fn /{fn=$2; sub(/\(.*/,"",fn)} /_HTEMP\(S\)/{ if ($0 !~ /fn _HTEMP/) print fn }' "$f"
done | sort | uniq -c | awk '{print $2":"$1}')
uses=$(echo "$ht_attr" | grep -c ':' || true)
want_total=0
for row in $HT_SPEC; do want_total=$((want_total + ${row#*:})); done
got_total=0
bad3=""
for row in $HT_SPEC; do
    wfn=${row%%:*}; wn=${row#*:}
    gn=$(echo "$ht_attr" | sed -n "s/^${wfn}:\\([0-9]*\\)\$/\\1/p")
    [ -z "$gn" ] && gn=0
    got_total=$((got_total + gn))
    if [ "$gn" -ne "$wn" ]; then bad3="$bad3 $wfn want $wn got $gn;"; fi
done
all_total=$(grep -rn '_HTEMP(S)' $SRC | grep -v 'fn _HTEMP' | wc -l)
if [ -n "$bad3" ] || [ "$all_total" -ne "$want_total" ]; then
    echo "FAIL hidden_temp_census axis 3: a lowering lost (or gained) its scratch slot:$bad3 total want $want_total got $all_total"
    echo "    attribution:"; echo "$ht_attr" | sed 's/^/      /'
    fail=$((fail+1))
else
    echo "  ok: axis 3 — $all_total _HTEMP call sites, attributed exactly ($HT_SPEC)"
fi

# ── axis 5 — WHERE a global slot may be registered at all ────────────────────────────────
# ⛔ Axes 1 and 2 only pin the NAME (offset 0). The defect this bite repaired was a global
# registered with a REAL NAME from inside a fn body — `PARSE_STRUCT_INIT` running with
# GINFN == 1 — which is invisible to both of them; 12 of the 13 live `_varn_base` sites are
# outside their scan. Review round 2. "Reachable with GINFN == 1" is not decidable by grep, so
# this attributes every registration to its ENCLOSING FN and pins that table: a new one lands
# either as a new fn (a new row) or as a bump to an existing count, and either way it is NAMED
# at the source with the reviewer asked to say which arm it is on.
#
# 6.6.6: `_gv_reg8` is the pass-1 destructure's per-name registration (moved out of
# PARSE_GVAR_REG, which was 4 and is now 1) — declaration zone only, never inside a fn.
#
# 6.6.8: `_HTNAMED` (parse/switch.cyr) is a `for x in ...` loop variable. Its global arm runs only with
# GINFN != 1 (top level — inside a fn it is a frame slot), and the loop's SCOPE_POP takes the
# name out of scope (tests/gates/frontend/toplevel_for_in.sh pins both).
#
# 6.6.12: `_gci_toplevel` (parse/decl/struct_copy.cyr) is a top-level struct copy-init after the first
# statement (`var G: Pt = A;` / `= X.f;`), registered INLINE. Reached only from
# `_try_struct_copy_init` under GINFN != 1 — top level, never inside a fn.
# 6.7.23: the registration is `_gci_reg`'s, which an inline enum's constructor shares (`var g: E = V(5);` after the
# first statement, `_eu_gvar`, types/enum_union.cyr: under GINFN != 1 too).
#
# The ONE arm that legitimately runs inside a fn is PARSE_ARRAY's static-array fallback (an
# array over the per-fn frame budget, or any array under CYRIUS_STACK_ARRAYS=0). It is safe
# because `_fs_push` (parse/state.cyr) scopes the NAME to the block — that scoping is what
# `tests/gates/codegen/fn_local_storage_class.sh` axes 2/3/4/9 assert behaviourally, which is
# the other, non-textual half of this axis.
#
# 6.7.2: `_cst_record` (parse/fn/const_eval.cyr) registers a top-level `const`'s SIZE-0 slot from the pass-1
# pre-scan (`_cst_prepass`), which walks brace depth 0 only — top level, never inside a fn (a
# const inside a fn is a local const, in its own table, with no slot).
# 6.8.2: `_cst_reslot` (the same file) registers that slot again above an enum member of the const's name declared
# before it, from PARSE_ENUM_DEF's pass 1 - top level only, the old slot SVDEAD.
#
# 6.7.7 (B4): `_tup_greg` (parse/decl/tuple_lit.cyr) registers a tuple global after the first statement — a
# literal's (`var G = (1, 2);`, `_tup_lit_global`, PARSE_STRUCT_INIT's shape) and, since T5, a capture's
# (`var G: (i64, i64) = f();`, `_tup_cap_global`). Both are reached from PARSE_VAR's `_tup_var` only
# under GINFN != 1 (in a fn each is a frame block, `_tup_lres`): top level, never inside a fn.
#
# 6.7.8 (the checked dyn, D5): `_dyn_vt_reg` (parse/types/dyn.cyr) registers a trait object's VTABLE at
# the first forming of a (trait, type) pair — usually inside a fn body, and DELIBERATELY one global
# for the whole program: it holds only fn addresses, every forming site stores the same words before
# the dyn is built (so recursion, threads and files share nothing a writer could disagree on), and it
# is named nothing and SVDEAD, so FINDVAR never answers with it (axis 1 exempts it by its `_dvt`).
# The second in-fn arm, after PARSE_ARRAY's.
#
# 6.7.10 (P5-B): `_cov_greg` (parse/cov.cyr) registers the execution-coverage mode's two hidden
# globals — the counter band and the fn map — from `_cov_pass1` at the end of pass 1, mode on only:
# top level, never inside a fn. Named nothing and SVDEAD (axis 1 exempts it by its `_cvi`), and
# program-wide by design: one counter per fn for the whole process.
#
# 6.8.4 (D8): `_zw_slot` (parse/decl/gvar.cyr) keeps the slot of a declaration-zone global that names a struct declared
# below it, from pass 1's scan (`_tl_var1`) - top level only. PARSE_GVAR_REG writes the same slot when it is read.
VN_SPEC="PARSE_VAR:4 PARSE_GVAR_REG:1 _gv_reg8:1 PARSE_STRUCT_INIT:1 PARSE_GVAR_ARR:1 PARSE_ENUM_DEF:1 PARSE_ARRAY:1 _HTEMP:1 _HTNAMED:1 _gci_reg:1 _cst_record:1 _cst_reslot:1 _tup_greg:1 _dyn_vt_reg:1 _cov_greg:1 _zw_slot:1"
vn_attr=$(for f in $(find src/frontend src/common src/backend -name '*.cyr'); do
    awk '/^fn /{fn=$2; sub(/\(.*/,"",fn)} /S64\(_varn_base/{print fn}' "$f"
done | sort | uniq -c | awk '{print $2":"$1}')
vn_want=0
for row in $VN_SPEC; do vn_want=$((vn_want + ${row#*:})); done
vn_bad=""
vn_got=0
for row in $VN_SPEC; do
    wfn=${row%%:*}; wn=${row#*:}
    gn=$(echo "$vn_attr" | sed -n "s/^${wfn}:\\([0-9]*\\)\$/\\1/p")
    [ -z "$gn" ] && gn=0
    vn_got=$((vn_got + gn))
    if [ "$gn" -ne "$wn" ]; then vn_bad="$vn_bad $wfn want $wn got $gn;"; fi
done
# the total is counted a DIFFERENT way (a flat grep, not the awk attribution), so a site in a
# fn the spec does not name — or in no fn at all — cannot be absorbed by the per-fn sums.
if [ -n "$vn_bad" ] || [ "$scanned" -ne "$vn_want" ] || [ "$vn_got" -ne "$vn_want" ]; then
    echo "FAIL hidden_temp_census axis 5: a GLOBAL slot is registered somewhere new:$vn_bad total want $vn_want, flat grep $scanned, attributed $vn_got"
    echo "    attribution:"; echo "$vn_attr" | sed 's/^/      /'
    echo "    A registration inside a fn body is a per-program global shared by recursion, threads"
    echo "    and every later file. If the new site is genuinely top-level-only, add its fn here."
    echo "    The in-fn arms allowed today are PARSE_ARRAY's static-array fallback, whose NAME is scoped"
    echo "    by _fs_push (src/frontend/parse/state.cyr), and _dyn_vt_reg's vtable (named nothing, SVDEAD)."
    fail=$((fail+1))
else
    echo "  ok: axis 5 — $scanned global registrations attributed exactly ($VN_SPEC)"
fi

# ── axis 4 — FINDVAR still skips dead slots ──────────────────────────────────────────────
# The top-level arm of _HTEMP relies on it; without the skip, a top-level `switch` puts a
# name-0 global back in the lookup table and axis 1 would pass while the defect is live.
if grep -q 'GVDEAD(S, vi)' src/frontend/parse/types/lookup.cyr; then
    echo "  ok: axis 4 — FINDVAR consults GVDEAD"
else
    echo "FAIL hidden_temp_census axis 4: FINDVAR no longer skips dead global slots (GVDEAD)"
    fail=$((fail+1))
fi

if [ "$fail" -ne 0 ]; then exit 1; fi
echo "PASS hidden_temp_census ($scanned global + $scanned2 frame registrations scanned; none under name 0 in any spelling; every global registration attributed to a declaration parser; $all_total _HTEMP users attributed across $uses fns; FINDVAR skips dead slots)"
