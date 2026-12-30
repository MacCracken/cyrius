#!/bin/sh
# v6.5.26 — a FULL-STDLIB program must build for Windows, and the PE base-relocation table
# must not be a fixed ceiling.
#
# THE BUG. `_pe_layout` collected DIR64 relocation sites into a FIXED 64 KB window at
# S + 0x1DC000 = 8192 u64 slots, and overflowing it was a hard `error: PE reloc table full
# (8192)` with no binary. The 26-module `folds_agnos_parity.sh` preamble + `lib/random.cyr`
# + any one fold is past that ceiling, so **no full-stdlib Windows program could be built at
# all**. Measured: cap 8192 reports FULL, cap 16384 fits, so the real requirement for the
# largest fold (mabda) is between 8k and 16k slots.
#
# ⚠ IT COULD NOT BE RAISED IN PLACE. The window was exactly 64 KB and `0x1DC000 + 0x10000`
# IS `0x1EC000` = `gvar_initval` — zero adjacent slack — so growing it would have MOVED a
# region, i.e. a heap LAYOUT change and a two-step bootstrap. It is now lazily allocated
# (`_pe_reloc_base`, cap `_PE_RELOC_CAP` = 65536) per the v6.4.75 `_fnvb_base` precedent: no
# region moves, no layout change, and non-PE targets allocate nothing.
#
# ⛔ WHY IT WAS INVISIBLE FOR SO LONG, which is the part worth keeping: until v6.5.25 a PE
# build of the folded stdlib died EARLIER on `undefined variable 'SYS_IOCTL'`. A ceiling
# sitting behind a hard error cannot be observed. Fixing the earlier error is what exposed
# this one — so "the build fails" had TWO independent causes stacked, and clearing one only
# revealed the next.
#
# ⭐ THIS GATE IS ALSO THE `cycc_win` AXIS `folds_agnos_parity.sh` NEVER HAD. That gate has
# an agnos axis ONLY, which is precisely why a PE-only ceiling could sit here unnoticed
# while a green suite reported the folds fine.
#
# 6.7.22 — axis 3 looked for `S64(S + 0x1DC000` / `L64(S + 0x1DC000` only, so the table pointed back at the window
# (`_pe_reloc_base = S + 0x1DC000`) read as "only in prose". The address may stand in no code of the PE backend now,
# in hex or in decimal (an address computed some other way is not seen).
# And a fold absent from lib/ was a note, with the axis green. CHANGELOG [6.7.22]
#
# MUTATION (programs/dev/mutate.cyr runs these): a cap of 4,096 (the old one, 8,192, would do for the largest fold since
# 6.8.7: about 6,580 relocations, for a global's load and store take none); the table back in the fixed window, its
# address in hex, then in decimal; the heap map calling the window live; a function-table ceiling the Linux
# build needs more than.
# mutant: cap_4096 src/backend/pe/emit.cyr - "var _PE_RELOC_CAP        = 65536;" => "var _PE_RELOC_CAP        = 4096;" -> "axis 1 [mabda]: PE build hit the base-relocation ceiling"
# mutant: window_back src/backend/pe/emit.cyr - "_pe_reloc_base = alloc(_PE_RELOC_CAP * 8);" => "_pe_reloc_base = S + 0x1DC000;" -> "axis 3: the PE backend uses the fixed 0x1DC000 window again"
# mutant: window_decimal src/backend/pe/emit.cyr - "_pe_reloc_base = alloc(_PE_RELOC_CAP * 8);" => "_pe_reloc_base = S + 1949696;" -> "axis 3: the PE backend uses the fixed 0x1DC000 window again"
# mutant: map_live src/main.cyr - "#   0x1DC000  (FREED v6.5.26" => "#   0x1DC000  (v6.5.26" -> "axis 4: heap map still describes 0x1DC000"
# mutant: global_load_relocated src/backend/pe/emit.cyr _pe_reloc_layout "        if (rl_ft == 0) { if (_fx_rip(L64(_fixup_base + rl_fi * 16)) == 1) { rl_ft = 2; } }\n" => "" -> "axis 5: 66,000 loads and stores"
# mutant: relocs_before_dce src/backend/x86/fixup.cyr FIXUP "        if (dce == 0) { _pe_reloc_layout(S); _pe_layout_caps(S); }" => "        _pe_reloc_layout(S);\n        if (dce == 0) { _pe_layout_caps(S); }" -> "axis 5"
# mutant: linux_table_small src/frontend/parse/fn/table.cyr _fnt_grow "    if (nc > 131072) {" => "    if (nc > 2048) {" -> "axis 2: the Linux build of the same full-stdlib source regressed"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: no compiler at $CC"; exit 77; }
cd "$ROOT"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pe_reloc_cap_full_stdlib: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fail=0

# The FULL-STDLIB preamble this gate was measured at: 23 stdlib modules, dependency-ordered, then
# four folds and lib/random.cyr. Until 6.6.19 it was extracted from folds_agnos_parity.sh's LEAVES
# block; that gate includes each fold ALONE now (6.6.19 R3) and has no preamble, so the list lives
# here. It is a reloc LOAD, not a dependency list — each fold's bundle carries its own requires
# block — so do not shorten it to "what the folds need": that would stop measuring the ceiling.
cat > "$D/pre.txt" <<'PRE'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/result.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/io.cyr"
include "lib/fs.cyr"
include "lib/fnptr.cyr"
include "lib/tagged.cyr"
include "lib/mmap.cyr"
include "lib/net.cyr"
include "lib/ws.cyr"
include "lib/math.cyr"
include "lib/chrono.cyr"
include "lib/thread.cyr"
include "lib/thread_local.cyr"
include "lib/process.cyr"
include "lib/dynlib.cyr"
include "lib/fdlopen.cyr"
include "lib/tls.cyr"
include "lib/sakshi.cyr"
include "lib/sigil.cyr"
include "lib/patra.cyr"
include "lib/yukti.cyr"
include "lib/random.cyr"
PRE

npre=$(grep -c '^include' "$D/pre.txt" || true)
# axis 0 — anti-vacuous: if the preamble did not extract, every build below is trivial and
# would pass while testing nothing.
if [ "$npre" -lt 20 ]; then
    echo "  FAIL axis 0 (anti-vacuous): only $npre preamble includes extracted (expected 20+) — the probe is not a full-stdlib build, so it proves nothing about the ceiling"
    exit 1
fi
echo "  ok axis 0: a $npre-module full-stdlib preamble"

# --- axis 1: the largest folds must BUILD for Windows ---
# mabda is the biggest reloc consumer; yukti is the one SYS_IOCTL used to block; sigil is a
# third independent large fold.
for d in mabda yukti sigil; do
    [ -f "lib/$d.cyr" ] || { echo "  FAIL axis 1 [$d]: lib/$d.cyr is missing"; fail=1; continue; }
    grep -v "lib/$d\.cyr" "$D/pre.txt" > "$D/p.cyr"
    printf 'include "lib/%s.cyr"\nfn main(): i64 { return 0; }\n' "$d" >> "$D/p.cyr"
    CYRIUS_TARGET_WIN=1 "$CC" < "$D/p.cyr" > "$D/o.bin" 2>"$D/e.err" || true
    if grep -q "relocation table full\|reloc table full" "$D/e.err"; then
        echo "  FAIL axis 1 [$d]: PE build hit the base-relocation ceiling — raise _PE_RELOC_CAP"
        fail=1
    elif [ ! -s "$D/o.bin" ]; then
        echo "  FAIL axis 1 [$d]: PE build produced no binary"
        grep -m2 "^error" "$D/e.err" | sed 's/^/      /'
        fail=1
    else
        echo "  ok axis 1 [$d]: full-stdlib PE build succeeds ($(stat -c%s "$D/o.bin") B)"
    fi
done

# --- axis 2: the same sources must still build for LINUX (no regression) ---
# The reloc table is PE-only, but the lazy-alloc touched a shared emit file.
grep -v "lib/mabda\.cyr" "$D/pre.txt" > "$D/p.cyr"
printf 'include "lib/mabda.cyr"\nfn main(): i64 { return 0; }\n' >> "$D/p.cyr"
"$CC" < "$D/p.cyr" > "$D/o.bin" 2>"$D/e.err" || true
if [ ! -s "$D/o.bin" ]; then
    echo "  FAIL axis 2: the Linux build of the same full-stdlib source regressed"
    grep -m2 "^error" "$D/e.err" | sed 's/^/      /'
    fail=1
else
    echo "  ok axis 2: Linux build of the same source unaffected ($(stat -c%s "$D/o.bin") B)"
fi

# --- axis 3: the fixed 0x1DC000 window must be GONE from the emitter ---
# A future edit that reintroduces the hardcoded base silently reinstates the ceiling.
# Code, not prose: the address on a line before any `#`, in hex (any case, any leading zeros) or in decimal.
if grep -inE '^[^#]*(0x0*1DC000|1949696)' src/backend/pe/*.cyr > "$D/w.txt"; then
    echo "  FAIL axis 3: the PE backend uses the fixed 0x1DC000 window again — the ceiling is back:"
    sed 's/^/      /' "$D/w.txt"
    fail=1
else
    echo "  ok axis 3: no code of the PE backend names the fixed 0x1DC000 window, in hex or in decimal"
fi

# --- axis 4: the heap map must record 0x1DC000 as freed ---
# The map is machine-read; leaving a live-looking region there invites a future overlap.
if grep -qE '^#   0x1DC000  \(FREED' src/main.cyr; then
    echo "  ok axis 4: heap map records 0x1DC000 as FREED"
else
    echo "  FAIL axis 4: heap map still describes 0x1DC000 as a live region — it is now lazily allocated"
    fail=1
fi

# --- axis 5: CYRIUS_DCE=1 — the table holds the relocations of the code that stays (6.8.6) ---
# It was filled from the longer code first and once more behind it: 66,000 relocations in a dead fn refused an image that
# keeps two, and a table over 75 % full said so twice.
# 6.8.7: a global's address takes one, its load and its store none (x86/emit.cyr `_ev_rip`).
stores() {   # stores <n> <fn> <value>: a program whose fn <fn> stores <value> in a global n times
    awk -v n="$1" -v f="$2" -v v="$3" 'BEGIN { print "var G = 0;"; print "fn " f "(): i64 {"; for (i = 0; i < n; i++) print "    G = " v ";"; print "    return 7;"; print "}"
        if (f != "main") print "fn main(): i64 { return 7; }"; print "var e = main();"; print "syscall(60, e);" }'
}
stores 66000 dead '&G' > "$D/dead.cyr"; stores 50000 main '&G' > "$D/live.cyr"; stores 66000 main 'G + 1' > "$D/none.cyr"
rc=0; CYRIUS_TARGET_WIN=1 "$CC" < "$D/none.cyr" > "$D/o.bin" 2> "$D/e.err" || rc=$?
if [ "$rc" = 0 ] && [ -s "$D/o.bin" ] && ! grep -q 'relocation' "$D/e.err"; then echo "  ok axis 5: 66,000 loads and stores of a global take no relocation"
else echo "  FAIL axis 5: 66,000 loads and stores of a global: rc $rc: $(grep -m1 relocation "$D/e.err")"; fail=1; fi
rc=0; CYRIUS_TARGET_WIN=1 CYRIUS_DCE=1 "$CC" < "$D/dead.cyr" > "$D/o.bin" 2> "$D/e.err" || rc=$?
rc0=0; CYRIUS_TARGET_WIN=1 CYRIUS_DCE=0 "$CC" < "$D/dead.cyr" > "$D/o0.bin" 2> "$D/e0.err" || rc0=$?
if [ "$rc" = 0 ] && [ -s "$D/o.bin" ] && [ "$(wc -c < "$D/o.bin")" -lt 8192 ] && [ "$rc0" = 1 ] && grep -q 'base-relocation table full' "$D/e0.err"; then
    echo "  ok axis 5: 66,000 relocations of a dead fn refuse the image without the flag, and with it none of them is in the table ($(wc -c < "$D/o.bin") B)"
else
    echo "  FAIL axis 5: 66,000 relocations of a dead fn: rc $rc with the flag (want 0), rc $rc0 without (want 1): $(head -1 "$D/e.err")"
    fail=1
fi
for d in 0 1; do
    CYRIUS_TARGET_WIN=1 CYRIUS_DCE=$d "$CC" < "$D/live.cyr" > "$D/o.bin" 2> "$D/e.err" || true
    n=$(grep -c 'base-relocation table is over 75% full' "$D/e.err" || true)
    if [ -s "$D/o.bin" ] && [ "$n" = 1 ]; then echo "  ok axis 5: 50,000 live ones, CYRIUS_DCE=$d: one warning"
    else echo "  FAIL axis 5: 50,000 live relocations, CYRIUS_DCE=$d: $n warnings (want 1), $(wc -c < "$D/o.bin") B"; fail=1; fi
done

[ "$fail" -eq 0 ] || { echo "FAIL: pe-reloc-cap-full-stdlib"; exit 1; }
echo "PASS: pe-reloc-cap-full-stdlib — full-stdlib Windows builds succeed; the relocation table is lazily allocated, not a fixed 64 KB ceiling"
