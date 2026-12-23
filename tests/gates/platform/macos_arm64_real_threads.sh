#!/bin/sh
# macos_arm64_real_threads.sh — v6.5.44 (band J phase 2)
#
# Pins the arm64-macOS thread primitive: `syscall(1700, &tid, attr, &start, arg)` lowered to
# libSystem `pthread_create` through __got[5], and (6.7.22, axis 8) `syscall(1702, tid)` lowered to
# `pthread_detach` through __got[9].
#
# ⛔ WHY NOT bsdthread_create, WHICH IS WHAT THE ROADMAP PINNED FOR THIS SLOT. Measured on real
# ecb, from a real cyrius-compiled binary: `bsdthread_register` returns EINVAL (exit 22).
# Registration is ONE-SHOT PER PROCESS, and cyrius's arm64 Mach-O output is a dyld/LC_MAIN PIE
# that links /usr/lib/libSystem.B.dylib (src/backend/macho/emit_arm64.cyr), so libpthread's
# initializer spends it before any cyrius code runs. Going raw anyway would mean hand-building a
# pthread_t against libpthread INTERNALS — sig@0x00 (guarded by a per-process ptr_munge cookie),
# fun@0x90, arg@0x98, tsd@0xE0, a PAC modifier — none of which is stable ABI. The v6.5.43
# bsdthread routes are NOT wrong and are NOT removed: they are what the x86-macOS backend, a
# static no-libSystem binary where registration DOES work, uses (6.6.19; axis 6).
#
# ⚠ THE SLOT NUMBER IS NOT ARBITRARY and axis 3 is why this gate exists at all: __got[5] must
# actually be bound to _pthread_create. If someone reorders the GOT symbol list, this emitter
# silently calls whatever now sits in slot 5 — _fopen, say — with a thread's arguments. Nothing
# else in the tree couples those two facts.
#
# MUTATION of axes 4 and 8 (6.8.1; programs/dev/mutate.cyr runs these): a shim that emits.
# mutant: create_shim_emits src/backend/common/foreign_shims.cyr - "fn EMACHO_PTHREAD_CREATE_ARM(S): i64 { return 0; }" => "fn EMACHO_PTHREAD_CREATE_ARM(S): i64 { EB(S, 0x90); return 0; }" -> "has no return-0 EMACHO_PTHREAD_CREATE_ARM shim"
# mutant: detach_shim_emits src/backend/common/foreign_shims.cyr - "fn EMACHO_PTHREAD_DETACH_ARM(S): i64 { return 0; }" => "fn EMACHO_PTHREAD_DETACH_ARM(S): i64 { EB(S, 0x90); return 0; }" -> "has no return-0 EMACHO_PTHREAD_DETACH_ARM shim"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
PE="$ROOT/src/frontend/parse/expr/factor.cyr"   # 6.7.18: parse/expr.cyr split by seam
PC="$ROOT/src/frontend/parse/expr/callee.cyr"   # 6.7.20: the Mach-O reroute table, `_macho_route_lit`
AE="$ROOT/src/backend/aarch64/emit.cyr"
ME="$ROOT/src/backend/macho/emit_arm64.cyr"
FS="$ROOT/src/backend/common/foreign_shims.cyr"
fail() { echo "FAIL macos_arm64_real_threads: $1" >&2; exit 1; }
# A line / slot number read with grep ends in `|| true`: under bash -eo pipefail a search that finds
# nothing ended the gate there, before the check below it could name what is missing.

# ── axis 1: the reroute exists, is arm64-Mach-O-guarded, and matches the right arity ──
# 6.7.20: the 1700 row of `_macho_route_lit` (one table for every Mach-O parse-time reroute), in its `tgt == 2` block,
# firing at argc 5; _pf_syscall routes Mach-O through that table (`_macho_routed`).
MRL=$(awk 'index($0, "fn _macho_route_lit(") == 1 {s = 1} s {print} s && /^}/ {exit}' "$PC")
[ -n "$MRL" ] || fail "_macho_route_lit (the Mach-O reroute table) is missing from callee.cyr"
[ "$(printf '%s\n' "$MRL" | grep -c 'n == 1700')" = 1 ] || fail "the 1700 (pthread_create) reroute is missing from _macho_route_lit, or there are two"
[ "$(cat "$PE" "$PC" | grep -c '== 1700)')" = 1 ] || fail "a 1700 reroute outside _macho_route_lit"
L=$(printf '%s\n' "$MRL" | grep -n 'n == 1700' | cut -d: -f1 || true)
OPEN=$(printf '%s\n' "$MRL" | awk -v L="$L" 'NR < L && /if \(tgt == [0-9]\) \{/ {o = NR} END {print o}')
[ -n "$OPEN" ] && printf '%s\n' "$MRL" | sed -n "${OPEN}p" | grep -q 'tgt == 2' \
    || fail "the 1700 reroute is not inside the tgt == 2 (arm64 Mach-O) block — on any other target it would emit a GOT call into a binary with no GOT"
DEPTH=$(printf '%s\n' "$MRL" | sed -n "${OPEN},$((L - 1))p" | sed 's/#.*//' \
    | awk '{n = gsub(/\{/, "{"); m = gsub(/\}/, "}"); d += n - m} END {print d}')
[ "$DEPTH" -ge 1 ] || fail "the 1700 row sits AFTER the tgt == 2 block closes (brace depth $DEPTH), so it is unguarded"
printf '%s\n' "$MRL" | sed -n "${L}p" | grep -q 'if (a == 5) { EMACHO_PTHREAD_CREATE_ARM(S); } return 5; }' \
    || fail "the 1700 reroute does not require argc == 5 — pthread_create takes 4 args plus the number, and a wrong arity would mis-pop the stack"
grep -q '_macho_routed(S, sc_num, argc)' "$PE" || fail "_pf_syscall does not route a Mach-O syscall through _macho_routed"

# ── axis 2: the emitter calls through the GOT, not a syscall ──────────────────────────
grep -q 'fn EMACHO_PTHREAD_CREATE_ARM' "$AE" || fail "EMACHO_PTHREAD_CREATE_ARM missing from the aarch64 backend"
SLOT=$(sed -n '/fn EMACHO_PTHREAD_CREATE_ARM/,/^}/p' "$AE" | grep -oE '_EMACHO_BLR_GOT\(S, [0-9]+\)' | grep -oE '[0-9]+' || true)
[ -n "$SLOT" ] || fail "EMACHO_PTHREAD_CREATE_ARM does not call _EMACHO_BLR_GOT — a raw svc here would be bsdthread_create, which EINVALs in a libSystem process"

# ── axis 3: that GOT slot really is _pthread_create ───────────────────────────────────
# The bind order in EMITMACHO_ARM64 is the source of truth; count the binds before this one.
IDX=$(grep -n '_macho_wbindsym(O, o, "' "$ME" | grep -n '_pthread_create' | cut -d: -f1 || true)
[ -n "$IDX" ] || fail "no _pthread_create bind found in the Mach-O writer — the symbol was renamed or removed"
ACTUAL=$((IDX - 1))
[ "$SLOT" = "$ACTUAL" ] \
    || fail "EMACHO_PTHREAD_CREATE_ARM calls __got[$SLOT] but _pthread_create is bound at __got[$ACTUAL] — the emitter would call the wrong libSystem function with a thread's arguments"

# ── axis 4: the return-0 shim every other backend takes (the v6.4.26 trap) ────────────
# parse_expr references EMACHO_PTHREAD_CREATE_ARM in ALL forks; the shim is written once, in
# src/backend/common/foreign_shims.cyr since 6.8.1 (every driver includes and builds with it:
# foreign_shims_once.sh). Axis 8 reads EMACHO_PTHREAD_DETACH_ARM's the same way.
[ "$(grep -cE '^fn EMACHO_PTHREAD_CREATE_ARM\(S\): i64 \{ return 0; \}' "$FS")" = 1 ] \
    || fail "src/backend/common/foreign_shims.cyr has no return-0 EMACHO_PTHREAD_CREATE_ARM shim — the non-aarch64 forks will not link"

# ── axis 5: 1700 is registered as routed, or the v6.5.43 diagnostic false-positives ───
grep -q 'n == 1700' "$AE" || fail "_macho_arm_routes does not claim 1700 — every thread_create would warn 'syscall not routed'"

# ── axis 6: THREADS_CONCURRENT is HONEST on every backend ─────────────────────────────
# The capability the crossos discriminator guards on. A backend that runs the body INLINE
# (`fncall1` directly inside thread_create) must declare 0; declaring 1 there would make
# thread_runs_concurrently.tcyr assert against a serial backend and fail the release gate.
# Windows is NOT a serial peer: thread_create is CreateThread (v6.0.61). This axis listed it
# among the serial peers from v6.5.44 to 6.6.15 and so ENFORCED the stale 0 (CHANGELOG [6.6.16]).
# agnos (6.8.1) is both: it ASKS the kernel, and each answer picks its mechanism.
grep -qE '^var THREADS_CONCURRENT = _agnos_threads\(\);' "$ROOT/lib/thread_agnos.cyr" \
    || fail "lib/thread_agnos.cyr does not take THREADS_CONCURRENT from the kernel's answer (_agnos_threads()) — a constant is wrong on one of the two kernels it runs on"
# Assert the MECHANISM, not only the value: each value below is justified by what that
# backend's thread_create body actually does, so read the body (fn line to its closing `}`).
_tc_body() { awk '/^fn thread_create\(/{p=1} p{print} p&&/^}/{exit}' "$ROOT/$1"; }
_tc_body lib/thread_agnos.cyr | grep -qF 'if (_agnos_threads() == 0) { return _thr_serial(fp, arg); }' \
    || fail "lib/thread_agnos.cyr's thread_create does not run the serial body exactly where _agnos_threads() is 0 — THREADS_CONCURRENT would not say what it does"
_tc_body lib/thread_agnos.cyr | grep -qF 'return _thr_start(fp, arg, _THR_JOINABLE);' \
    || fail "lib/thread_agnos.cyr's thread_create does not start a thread where _agnos_threads() is 1"
awk '/^fn _thr_serial\(/{p=1} p{print} p&&/^}/{exit}' "$ROOT/lib/thread_agnos.cyr" | grep -q 'fncall1(fp, arg)' \
    || fail "lib/thread_agnos.cyr's _thr_serial no longer runs the body inline (fncall1)"
# (6.7.19: its parameter block is a stack block, so the call reads `syscall(61447, &a)`; 6.7.22: the
# thread enters through `_thr_win_entry`, which runs the body and gives the slot block back.)
_tc_body lib/thread_win.cyr | grep -q 'syscall(61447, &a)' \
    || fail "lib/thread_win.cyr's thread_create no longer calls CreateThread (reroute 0xF007 = 61447), so THREADS_CONCURRENT = 1 is no longer justified"
if _tc_body lib/thread_win.cyr | grep -q 'fncall1('; then
    fail "lib/thread_win.cyr's thread_create runs a body inline (fncall1) — that is a serial backend, and THREADS_CONCURRENT = 1 would be a lie"
fi
_tc_body lib/thread_win.cyr | grep -q '&_thr_win_entry);' \
    || fail "lib/thread_win.cyr's thread_create does not start the thread on _thr_win_entry — nothing else gives its slot block back (1 KB a thread)"
WE=$(awk '/^fn _thr_win_entry\(/{p=1} p{print} p&&/^}/{exit}' "$ROOT/lib/thread_win.cyr" | sed 's/#.*//')
WB=$(printf '%s\n' "$WE" | grep -n 'fncall1(' | cut -d: -f1 || true)
WC=$(printf '%s\n' "$WE" | grep -n 'syscall(61454, idx, 0);' | cut -d: -f1 || true)
WG=$(printf '%s\n' "$WE" | grep -n '_tlocal_pool_give(rec);' | cut -d: -f1 || true)
[ -n "$WB" ] && [ -n "$WC" ] && [ -n "$WG" ] && [ "$WB" -lt "$WC" ] && [ "$WC" -lt "$WG" ] \
    || fail "_thr_win_entry must run the body, clear the TLS index, then give the slot block back, in that order — a block given back while the index still names it is two threads' slots"
grep -qE '^var THREADS_CONCURRENT = 1;' "$ROOT/lib/thread_win.cyr" \
    || fail "lib/thread_win.cyr's thread_create is CreateThread (real threads) but it does not declare THREADS_CONCURRENT = 1"
grep -qE '^var THREADS_CONCURRENT = 1;' "$ROOT/lib/thread.cyr" \
    || fail "lib/thread.cyr uses real clone(2) threads but does not declare THREADS_CONCURRENT = 1"
# macOS (6.6.19): BOTH Mach-O arches start real threads, so thread_macos.cyr declares each
# capability ONCE, unconditionally, as 1 — and each arm's MECHANISM is read to justify it.
# ⚠ Each arm's thread start is its own `_thr_spawn`, read out of that arm's #ifdef block; the shared
# thread_create and thread_create_detached call it (6.7.22: until then each arm had a thread_create).
TM="$ROOT/lib/thread_macos.cyr"
_tm_arm() { awk -v g="$1" '$0 == g {a = 1; next} a && /^#endif$/ {exit} a' "$TM"; }
_tm_fn() { awk -v n="fn $1(" 'index($0, n) == 1 {p = 1} p {print} p && /^}/ {exit}'; }
X86=$(_tm_arm '#ifndef CYRIUS_ARCH_AARCH64')
A64=$(_tm_arm '#ifdef CYRIUS_ARCH_AARCH64')
[ -n "$X86" ] && [ -n "$A64" ] || fail "could not read thread_macos.cyr's two arch arms — the gate is blind, not the code clean"
NTC=$(grep -cE '^var THREADS_CONCURRENT = ' "$TM" || true)
NCB=$(grep -cE '^var CHAN_BLOCKING = ' "$TM" || true)
[ "$NTC" = 1 ] && [ "$NCB" = 1 ] \
    || fail "lib/thread_macos.cyr declares THREADS_CONCURRENT $NTC times and CHAN_BLOCKING $NCB times — both arches are real, so each is declared once, unconditionally"
grep -qE '^var THREADS_CONCURRENT = 1;' "$TM" && grep -qE '^var CHAN_BLOCKING = 1;' "$TM" \
    || fail "lib/thread_macos.cyr does not declare THREADS_CONCURRENT = 1 and CHAN_BLOCKING = 1"
[ "$(grep -cE '^fn thread_create\(fp, arg\): i64 \{ return _thr_spawn\(fp, arg, 0\); \}' "$TM")" = 1 ] \
    || fail "lib/thread_macos.cyr's thread_create is not _thr_spawn(fp, arg, 0), so the two arms' starts read below are not what it runs"
printf '%s\n' "$A64" | _tm_fn _thr_spawn | grep -q 'syscall(1700, ' \
    || fail "the arm64 arm's _thr_spawn no longer calls pthread_create (1700), so THREADS_CONCURRENT = 1 is not justified there"
XTC=$(printf '%s\n' "$X86" | _tm_fn _thr_spawn)
printf '%s' "$XTC" | grep -q 'sys_bsdthread_create(' \
    || fail "the x86 arm's _thr_spawn does not call sys_bsdthread_create — x86 macOS has no other way to start a thread (no libSystem, no __got)"
if printf '%s' "$XTC" | grep -q 'fncall1('; then
    fail "the x86 arm's _thr_spawn runs a body inline (fncall1) — that is the pre-6.6.19 serial backend, and THREADS_CONCURRENT = 1 would be a lie"
fi
# The trampoline never returns (there is no return address above it): it ends the thread with
# bsdthread_terminate, which also frees the thread's own stack — join does not.
LAST=$(printf '%s\n' "$X86" | _tm_fn _thr_start | grep -oE 'sys_[a-z_]+\(' | tail -1 || true)
[ "$LAST" = "sys_bsdthread_terminate(" ] \
    || fail "the x86 trampoline _thr_start does not end in sys_bsdthread_terminate (last call: '$LAST') — it would return off the top of a stack with no return address"
# bsdthread_register succeeds with POSITIVE feature bits (ach: 0x400001DF) and answers -EINVAL
# once registered, inherited across fork: `r != 0` would refuse every thread.
REG=$(printf '%s\n' "$X86" | _tm_fn _thr_register)
printf '%s' "$REG" | grep -q 'if (r < 0)' && printf '%s' "$REG" | grep -q '0 - 22' \
    || fail "_thr_register must accept r >= 0 (feature bits) and -22 (already registered, inherited across fork)"
# -22 means "ours" only while nothing else registers first. The syscall peers DEFINE the wrapper.
OTHER=$(grep -l 'sys_bsdthread_register(' "$ROOT"/lib/*.cyr | grep -v '/lib/thread_macos\.cyr$' \
    | while read -r f; do grep 'sys_bsdthread_register(' "$f" | grep -qv '^fn sys_bsdthread_register(' && echo "$f"; done || true)
[ -z "$OTHER" ] || fail "a lib/ file other than thread_macos.cyr calls sys_bsdthread_register — _thr_register would read its registration as its own: $OTHER"

# ── axis 7: pthread_create's int result is sign-extended (sxtw x0, w0) ───────────────────
# AAPCS64 leaves x0[63:32] unspecified for an int return and thread_macos.cyr's `rc != 0` reads
# all 64 bits, so a success with dirty upper bits reads as failure while the thread runs. ecb
# measures clean upper bits today, so this is conformance: hardware cannot catch a regression,
# which is why (b) checks the EMITTED words. (a) source order, the macos_arm64_libsystem_fork
# axis 7 shape; (b) a cross-built probe with exactly two 1700 sites and no 1701 must carry two
# `blr x16` (0xD63F0200) words immediately followed by `sxtw x0, w0` (0x93407C00). Measured at
# 6.6.18: old 0, patched 2. CHANGELOG [6.6.18]
PB=$(awk -v n="fn EMACHO_PTHREAD_CREATE_ARM(" 'index($0, n) == 1 {s = 1} s {print} s && /^}/ {exit}' "$AE")
LBLR=$(printf '%s\n' "$PB" | awk '/_EMACHO_BLR_GOT\(S, 5\)/ {print NR; exit}')
LSX=$(printf '%s\n' "$PB" | awk '/EW\(S, 0x93407C00\)/ {print NR; exit}')
LRET=$(printf '%s\n' "$PB" | awk '/return 0;/ {r = NR} END {print r}')
[ -n "$LSX" ] || fail "EMACHO_PTHREAD_CREATE_ARM has no sxtw x0, w0 (0x93407C00) — pthread_create returns an int and x0's upper half is unspecified"
[ -n "$LBLR" ] && [ -n "$LRET" ] && [ "$LBLR" -lt "$LSX" ] && [ "$LSX" -lt "$LRET" ] \
    || fail "the sxtw must follow _EMACHO_BLR_GOT(S, 5) and precede the return"
CC=${CYCC:-"$ROOT/build/cycc"}
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL macos_arm64_real_threads: mktemp -d"; exit 1; }
trap 'rm -rf "$T"' EXIT
rc=0; (cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$T/cca" 2> "$T/cca.err") || rc=$?
[ "$rc" = 0 ] && [ -s "$T/cca" ] || fail "cross-building cycc_aarch64 from src failed (rc $rc): $(head -3 "$T/cca.err")"
chmod +x "$T/cca"
cat > "$T/p.cyr" <<'PROBE'
fn _p_body(a): i64 { return a; }
var _p_tid = 0;
var _p_r1 = syscall(1700, &_p_tid, 0, &_p_body, 0);
var _p_r2 = syscall(1700, &_p_tid, 0, &_p_body, 1);
PROBE
rc=0; CYRIUS_MACHO_ARM=1 "$T/cca" < "$T/p.cyr" > "$T/p.bin" 2> "$T/p.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/p.bin" ] || fail "the arm64 Mach-O probe did not compile (rc $rc): $(head -3 "$T/p.err")"
od -An -v -tx4 "$T/p.bin" | tr -s ' ' '\n' > "$T/w"
NBLR=$(awk '$0 == "d63f0200" {n++} END {print n + 0}' "$T/w")
NPAIR=$(awk 'p == "d63f0200" && $0 == "93407c00" {n++} {p = $0} END {print n + 0}' "$T/w")
[ "$NBLR" -ge 2 ] || fail "the probe holds $NBLR blr x16 words — expected at least the two pthread_create calls (the reader is blind)"
[ "$NPAIR" = 2 ] || fail "$NPAIR of the probe's 2 pthread_create calls are followed by sxtw x0, w0 — the int result's upper half reaches \`rc != 0\` unextended"

# ── axis 8 (6.7.22): 1702 -> libSystem pthread_detach, held exactly as 1700 is ──────────────
# lib/thread_macos.cyr joins on its own done word, so without this call libpthread kept every
# exited pthread and its stack for the life of the process (33 KB a thread on ecb, joined or
# detached). Axes 1-5 and 7 for the second number: one argc-2 row in the tgt == 2 block, the slot
# the writer binds, the stubs, the route query, the sign extension in the emitted words, and the
# one lib/ caller. The import tables themselves are macos_arm64_libsystem_fork.sh axis 3's.
# Mutations (6.7.22, each in a scratch copy, each RED): the emitter at __got[8]; the sxtw dropped;
# the row at argc 3; the row moved past the block; the x86 stub, the _macho_arm_routes line or the
# lib/ call removed.
[ "$(printf '%s\n' "$MRL" | grep -c 'n == 1702')" = 1 ] || fail "the 1702 (pthread_detach) reroute is missing from _macho_route_lit, or there are two"
L2=$(printf '%s\n' "$MRL" | grep -n 'n == 1702' | cut -d: -f1 || true)
OPEN2=$(printf '%s\n' "$MRL" | awk -v L="$L2" 'NR < L && /if \(tgt == [0-9]\) \{/ {o = NR} END {print o}')
[ "$OPEN2" = "$OPEN" ] || fail "the 1702 reroute is not in the tgt == 2 (arm64 Mach-O) block that holds 1700"
DEPTH2=$(printf '%s\n' "$MRL" | sed -n "${OPEN2},$((L2 - 1))p" | sed 's/#.*//' \
    | awk '{n = gsub(/\{/, "{"); m = gsub(/\}/, "}"); d += n - m} END {print d}')
[ "$DEPTH2" -ge 1 ] || fail "the 1702 row sits AFTER the tgt == 2 block closes (brace depth $DEPTH2), so it is unguarded"
[ "$(printf '%s\n' "$MRL" | sed -n "${L2}p" | grep -c 'if (a == 2) { EMACHO_PTHREAD_DETACH_ARM(S); } return 2; }')" = 1 ] \
    || fail "the 1702 reroute does not require argc == 2 — pthread_detach takes the pthread_t plus the number, and a wrong arity would mis-pop the stack"
DB=$(awk -v n="fn EMACHO_PTHREAD_DETACH_ARM(" 'index($0, n) == 1 {s = 1} s {print} s && /^}/ {exit}' "$AE")
[ -n "$DB" ] || fail "EMACHO_PTHREAD_DETACH_ARM missing from the aarch64 backend"
DSLOT=$(printf '%s\n' "$DB" | grep -oE '_EMACHO_BLR_GOT\(S, [0-9]+\)' | grep -oE '[0-9]+' || true)
DIDX=$(grep -n '_macho_wbindsym(O, o, "' "$ME" | grep -n '"_pthread_detach"' | cut -d: -f1 || true)
[ -n "$DIDX" ] || fail "no _pthread_detach bind found in the Mach-O writer"
[ "$DSLOT" = "$((DIDX - 1))" ] \
    || fail "EMACHO_PTHREAD_DETACH_ARM calls __got[$DSLOT] but _pthread_detach is bound at __got[$((DIDX - 1))]"
[ "$(grep -cE '^fn EMACHO_PTHREAD_DETACH_ARM\(S\): i64 \{ return 0; \}' "$FS")" = 1 ] \
    || fail "src/backend/common/foreign_shims.cyr has no return-0 EMACHO_PTHREAD_DETACH_ARM shim — the non-aarch64 forks will not link"
grep -q 'if (n == 1702) { return 1; }' "$AE" || fail "_macho_arm_routes does not claim 1702 — every thread_create would warn 'syscall not routed'"
cat > "$T/d.cyr" <<'PROBE'
var _p_r1 = syscall(1702, 0);
var _p_r2 = syscall(1702, 1);
PROBE
rc=0; CYRIUS_MACHO_ARM=1 "$T/cca" < "$T/d.cyr" > "$T/d.bin" 2> "$T/d.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/d.bin" ] || fail "the arm64 Mach-O pthread_detach probe did not compile (rc $rc): $(head -3 "$T/d.err")"
NDPAIR=$(od -An -v -tx4 "$T/d.bin" | tr -s ' ' '\n' | awk 'p == "d63f0200" && $0 == "93407c00" {n++} {p = $0} END {print n + 0}')
[ "$NDPAIR" = 2 ] || fail "$NDPAIR of the probe's 2 pthread_detach calls are a blr x16 followed by sxtw x0, w0"
NCALL=$(printf '%s\n' "$A64" | sed 's/#.*//' | grep -c 'syscall(1702, ' || true)
[ "$NCALL" = 1 ] || fail "lib/thread_macos.cyr's arm64 arm has $NCALL pthread_detach (1702) calls, expected the one after pthread_create — without it libpthread keeps every exited thread"

echo "PASS macos_arm64_real_threads (1700 -> __got[$SLOT] = _pthread_create, 1702 -> __got[$DSLOT] = _pthread_detach, arm64-Mach-O-guarded, stubbed in every fork, THREADS_CONCURRENT honest on every backend: 1 on Linux, both macOS arches (pthread_create / bsdthread_create) and Windows, the kernel's own answer on agnos; the int result sign-extended at $NPAIR/2 emitted sites)"
