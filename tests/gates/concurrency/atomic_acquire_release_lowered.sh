#!/bin/sh
# Gate: lib/atomic.cyr's atomic_load_acquire / atomic_store_release are `ldar` / `stlr` on aarch64 and
# fence-free plain accesses on x86_64 — and the two in-tree fenced halves use them (6.7.20,
# issues/archived/2026-12-07-atomic-has-no-acquire-load.md).
#
# THE DEFECT. lib/atomic.cyr had no acquire load or release store: atomic_load / atomic_store are
# atomicity-only (a plain `ldr` / `str` on aarch64), so a reader that checked a published flag and
# then read the data behind it had nothing ordering the second load after the first unless it paid
# a full `dmb ish` (atomic_fence, an out-of-line call) after the read. The filed probe's aarch64
# build carried zero `ldar` / `stlr`.
#
# ⚠ WHY CODEGEN, NOT A STRESS RUN. qemu-user does not exhibit aarch64 reordering (CHANGELOG [6.5.39]:
# 0 bad runs in 150 for a known-broken mutant), so the property is pinned at the instruction level,
# exact and host-independent — the lazy_init_release_fence.sh reasoning.
# tests/tcyr/crossos/atomic_acquire_release.tcyr is the behaviour row (100000 two-thread handoffs on
# the acquire / release pair; an ordering row only on real aarch64 cores — pi, ecb).
#
# AXES
#   A1  aarch64 ELF (the tree's cross compiler), static: the probe's binary carries `ldar x0, [x0]`
#       (C8DFFC00) and `stlr x1, [x0]` (C89FFC01) words.
#   A2  aarch64 Mach-O (CYRIUS_MACHO_ARM=1), static: the same two words.
#   A3  aarch64 attribution (run under qemu-aarch64; a named SKIP of this axis alone without it): the
#       probe scans its OWN code between fn addresses (fns are laid out in source order — the probe
#       checks that): atomic_load_acquire holds one `ldar` and no `stlr`, atomic_store_release one
#       `stlr` and no `ldar`; neither holds a `dmb ish` nor a `bl` to atomic_fence. Calibrated:
#       atomic_fence's own body holds one `dmb ish` and the probe's _calib (one atomic_fence() call)
#       one such `bl` — a scanner that finds nothing cannot pass. The filed writer / reader round
#       trip answers 42.
#   X1  x86_64 (native run): neither fn holds an `mfence` (0F AE F0) or a `call` to atomic_fence;
#       calibrated the same way (atomic_fence's body: one mfence; _calib: one call). Round trip 42.
#   L   the global allocator's spinlock (6.8.0, issues/archived/2026-12-19-the-allocator-lock-keeps-two-x86-fences.md),
#       in the same probe, which includes lib/alloc.cyr: on x86_64 (native run) neither
#       _alloc_lock_acquire nor _alloc_lock_release holds an `mfence` or a `call` to atomic_fence
#       (`lock cmpxchg` is the barrier, and a plain store is a release under TSO); on aarch64 (the A3
#       run, skipped with it) each `bl`s atomic_fence exactly once and holds no `dmb ish` of its own.
#       On both, acquire calls atomic_cas once and release atomic_store once, and the lock is taken
#       and given back with `_threads_active` set (alloc twice, alloc_fork_prepare holds it,
#       alloc_fork_release frees it). Source: the spin and the store stand outside every #if, each
#       fence alone under `#ifndef CYRIUS_ARCH_X86` (agent default a6, the form 6.8.1's fail-closed
#       sweep keeps).
#   D   the documented ordering: atomic_cas's comment and the stdlib reference's atomic_cas /
#       atomic_fetch_add rows name aarch64's acquire-release, not a "full memory barrier".
#   S   source: lib/freelist.cyr's _fl_lock_release is atomic_store_release(&_fl_lock, 0), and
#       lib/tls_native_hs12.cyr's _tn_ca_load_into publishes with atomic_store_release and reads the
#       state with atomic_load_acquire — with no atomic_fence() left in either fn (each paid a
#       `#ifdef CYRIUS_ARCH_AARCH64` full fence beside a plain access).
#
# MUTATION LEDGER (6.7.20, each measured RED, restored byte-identical): the aarch64 asm arms removed
# (both fns plain load64 / store64 everywhere) -> A1, A2, A3; atomic_fence() added to the x86 arm of
# either fn -> X1; `ldar` swapped into atomic_store_release's word -> A3; _fl_lock_release back to
# `#ifdef CYRIUS_ARCH_AARCH64 atomic_fence(); #endif atomic_store(&_fl_lock, 0)` -> S; the tls
# acquire fence restored after the loop -> S; either "full memory barrier" claim restored -> D.
# Axis L's (6.8.0), re-runnable with `cyrius run programs/dev/mutate.cyr tests/gates/concurrency/atomic_acquire_release_lowered.sh`:
# mutant: alloc_acq_fence_x86 lib/alloc.cyr _alloc_lock_acquire "    #ifndef CYRIUS_ARCH_X86\n    atomic_fence();   # acquire barrier\n" => "    atomic_fence();   # acquire barrier\n    #ifndef CYRIUS_ARCH_X86\n" -> "L x86_64: _alloc_lock_acquire calls atomic_fence"
# mutant: alloc_rel_fence_x86 lib/alloc.cyr _alloc_lock_release "    #ifndef CYRIUS_ARCH_X86\n    atomic_fence();   # release barrier\n" => "    atomic_fence();   # release barrier\n    #ifndef CYRIUS_ARCH_X86\n" -> "L x86_64: _alloc_lock_release calls atomic_fence"
# mutant: alloc_acq_fence_a64_gone lib/alloc.cyr _alloc_lock_acquire "    atomic_fence();   # acquire barrier\n" => "" -> "L aarch64: _alloc_lock_acquire calls atomic_fence"
# mutant: alloc_rel_fence_a64_gone lib/alloc.cyr _alloc_lock_release "    atomic_fence();   # release barrier\n" => "" -> "L aarch64: _alloc_lock_release calls atomic_fence"
# mutant: alloc_spin_in_ladder lib/alloc.cyr _alloc_lock_acquire "    while (atomic_cas(&_alloc_lock, 0, 1) == 0) { }\n    #ifndef CYRIUS_ARCH_X86\n" => "    #ifndef CYRIUS_ARCH_X86\n    while (atomic_cas(&_alloc_lock, 0, 1) == 0) { }\n" -> "L x86_64: _alloc_lock_acquire calls atomic_cas"
set -u
NAME=atomic_acquire_release_lowered
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $NAME: no build/cycc"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fail=0
bad() { echo "FAIL: $NAME: $*"; fail=1; }

cat > "$D/probe.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/atomic.cyr"
include "lib/alloc.cyr"

var payload = 0;
var flag = 0;

# Calibrates the call counter: exactly one direct call to atomic_fence.
fn _calib(): i64 {
    atomic_fence();
    return 0;
}

# The filed repro's writer / reader, on the acquire / release pair.
fn writer(): i64 {
    atomic_store(&payload, 42);
    atomic_store_release(&flag, 1);
    return 0;
}

fn reader(): i64 {
    if (atomic_load_acquire(&flag) == 0) { return 0 - 1; }
    return atomic_load(&payload);
}

# 4-aligned words equal to w in [a, b) — aarch64 instructions.
fn _words(a, b, w): i64 {
    var n = 0;
    var p = a;
    while (p + 4 <= b) {
        if (load32(p) == w) { n = n + 1; }
        p = p + 4;
    }
    return n;
}

# x86 `mfence` (0F AE F0) at any byte offset in [a, b).
fn _mfences(a, b): i64 {
    var n = 0;
    var p = a;
    while (p + 3 <= b) {
        if (load8(p) == 0x0F && load8(p + 1) == 0xAE && load8(p + 2) == 0xF0) { n = n + 1; }
        p = p + 1;
    }
    return n;
}

# Direct calls to `target` in [a, b): x86 `call rel32` (E8) at any byte offset, aarch64 `bl` words.
fn _calls_x86(a, b, target): i64 {
    var n = 0;
    var p = a;
    while (p + 5 <= b) {
        if (load8(p) == 0xE8) {
            var rel = load32(p + 1);
            if (rel >= 0x80000000) { rel = rel - 0x100000000; }
            if (p + 5 + rel == target) { n = n + 1; }
        }
        p = p + 1;
    }
    return n;
}

fn _calls_a64(a, b, target): i64 {
    var n = 0;
    var p = a;
    while (p + 4 <= b) {
        var w = load32(p);
        if ((w & 0xFC000000) == 0x94000000) {
            var imm = w & 0x3FFFFFF;
            if (imm >= 0x2000000) { imm = imm - 0x4000000; }
            if (p + imm * 4 == target) { n = n + 1; }
        }
        p = p + 4;
    }
    return n;
}

fn _kv(k, v): i64 {
    sys_write(1, k, strlen(k));
    print_num(v);
    sys_write(1, " ", 1);
    return 0;
}

fn main(): i64 {
    var la = &atomic_load_acquire;
    var sr = &atomic_store_release;
    var cs = &atomic_cas;
    var fe = &atomic_fence;
    var ca = &_calib;
    var wr = &writer;
    var ordered = 0;
    if (la < sr && sr < cs && fe < ca && ca < wr) { ordered = 1; }
    _kv("ordered=", ordered);
    _kv("ldar_load=", _words(la, sr, 0xC8DFFC00));
    _kv("stlr_store=", _words(sr, cs, 0xC89FFC01));
    _kv("ldar_store=", _words(sr, cs, 0xC8DFFC00));
    _kv("stlr_load=", _words(la, sr, 0xC89FFC01));
    _kv("dmb_new=", _words(la, cs, 0xD5033BBF));
    _kv("dmb_fence=", _words(fe, ca, 0xD5033BBF));
    _kv("mfence_new=", _mfences(la, cs));
    _kv("mfence_fence=", _mfences(fe, ca));
    _kv("fcall_x86_new=", _calls_x86(la, cs, fe));
    _kv("fcall_x86_calib=", _calls_x86(ca, wr, fe));
    _kv("fcall_a64_new=", _calls_a64(la, cs, fe));
    _kv("fcall_a64_calib=", _calls_a64(ca, wr, fe));
    # L: the allocator lock, bounded by the fn after it in lib/alloc.cyr.
    var aq = &_alloc_lock_acquire;
    var rl = &_alloc_lock_release;
    var fp = &alloc_fork_prepare;
    var st = &atomic_store;
    var lordered = 0;
    if (cs < aq && aq < rl && rl < fp) { lordered = 1; }
    _kv("lordered=", lordered);
    _kv("mfence_lock=", _mfences(aq, fp));
    _kv("dmb_lock=", _words(aq, fp, 0xD5033BBF));
    _kv("fcall_x86_acq=", _calls_x86(aq, rl, fe));
    _kv("fcall_x86_rel=", _calls_x86(rl, fp, fe));
    _kv("fcall_a64_acq=", _calls_a64(aq, rl, fe));
    _kv("fcall_a64_rel=", _calls_a64(rl, fp, fe));
    _kv("cas_x86_acq=", _calls_x86(aq, rl, cs));
    _kv("cas_a64_acq=", _calls_a64(aq, rl, cs));
    _kv("store_x86_rel=", _calls_x86(rl, fp, st));
    _kv("store_a64_rel=", _calls_a64(rl, fp, st));
    # Taken and given back as in a threaded program.
    _threads_active = 1;
    var p1 = alloc(16);
    var p2 = alloc(16);
    var after = _alloc_lock;
    alloc_fork_prepare();
    var held = _alloc_lock;
    alloc_fork_release();
    _threads_active = 0;
    var lrt = 0;
    if (p1 != 0 && p2 >= p1 + 16 && after == 0 && held == 1 && _alloc_lock == 0) { lrt = 1; }
    _kv("lock_rt=", lrt);
    writer();
    _kv("rt=", reader());
    _kv("rt2=", atomic_load_acquire(&payload));
    sys_write(1, "\n", 1);
    return 0;
}

var ec = main();
syscall(60, ec);
EOF

# want OUT KEY VALUE LABEL — the probe printed KEY=VALUE.
want() {
    grep -q "\(^\| \)$2=$3 " "$1" || bad "$4: $2 want $3, got: $(grep -o "\(^\| \)$2=[-0-9]*" "$1" | tr -d ' ')"
}
# words FILE HEX — the count of 4-aligned little-endian words equal to HEX in FILE.
words() { od -An -v -tx4 -w4 "$1" | grep -c " $2\$" || true; }

# ── A1 / A2 / A3: aarch64 ─────────────────────────────────────────────────────────────
( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> "$D/cc_a64.err" ) \
    || bad "the aarch64 cross compiler (src/main_aarch64.cyr) did not build: $(head -c 200 "$D/cc_a64.err")"
chmod +x "$D/cc_a64"
if [ -s "$D/cc_a64" ]; then
    ( cd "$ROOT" && "$D/cc_a64" < "$D/probe.cyr" > "$D/pa" 2> "$D/pa.err" ) \
        || bad "A1: the probe did not compile for aarch64 ELF: $(grep -m1 '^error' "$D/pa.err")"
    ( cd "$ROOT" && CYRIUS_MACHO_ARM=1 "$D/cc_a64" < "$D/probe.cyr" > "$D/pm" 2> "$D/pm.err" ) \
        || bad "A2: the probe did not compile for aarch64 Mach-O: $(grep -m1 '^error' "$D/pm.err")"
    for b in pa:A1 pm:A2; do
        f=${b%%:*}; ax=${b##*:}
        [ -s "$D/$f" ] || { bad "$ax: no binary"; continue; }
        nl=$(words "$D/$f" c8dffc00); ns=$(words "$D/$f" c89ffc01)
        [ "$nl" -ge 1 ] || bad "$ax: no \`ldar x0, [x0]\` (C8DFFC00) in the aarch64 probe — atomic_load_acquire is not an acquire load"
        [ "$ns" -ge 1 ] || bad "$ax: no \`stlr x1, [x0]\` (C89FFC01) in the aarch64 probe — atomic_store_release is not a release store"
    done
    if command -v qemu-aarch64 >/dev/null 2>&1 && [ -s "$D/pa" ]; then
        chmod +x "$D/pa"
        rc=0; timeout 60 qemu-aarch64 "$D/pa" > "$D/pa.out" 2>&1 || rc=$?
        [ "$rc" = 0 ] || bad "A3: the aarch64 probe exited $rc under qemu-aarch64: $(head -c 200 "$D/pa.out")"
        want "$D/pa.out" ordered 1 "A3 (fns in source order)"
        want "$D/pa.out" ldar_load 1 "A3 atomic_load_acquire's ldar"
        want "$D/pa.out" stlr_load 0 "A3 atomic_load_acquire holds no stlr"
        want "$D/pa.out" stlr_store 1 "A3 atomic_store_release's stlr"
        want "$D/pa.out" ldar_store 0 "A3 atomic_store_release holds no ldar"
        want "$D/pa.out" dmb_new 0 "A3 neither fn holds a dmb ish"
        want "$D/pa.out" fcall_a64_new 0 "A3 neither fn calls atomic_fence"
        want "$D/pa.out" dmb_fence 1 "A3 calibration (atomic_fence's own dmb ish)"
        want "$D/pa.out" fcall_a64_calib 1 "A3 calibration (_calib's bl atomic_fence)"
        want "$D/pa.out" rt 42 "A3 the filed writer / reader round trip"
        want "$D/pa.out" rt2 42 "A3 atomic_load_acquire of the payload"
        want "$D/pa.out" lordered 1 "L aarch64 (the lock's fns in source order, after atomic_cas)"
        want "$D/pa.out" fcall_a64_acq 1 "L aarch64: _alloc_lock_acquire calls atomic_fence (the acquire barrier)"
        want "$D/pa.out" fcall_a64_rel 1 "L aarch64: _alloc_lock_release calls atomic_fence (the release barrier)"
        want "$D/pa.out" dmb_lock 0 "L aarch64: the lock holds no dmb ish of its own"
        want "$D/pa.out" cas_a64_acq 1 "L aarch64: _alloc_lock_acquire calls atomic_cas"
        want "$D/pa.out" store_a64_rel 1 "L aarch64: _alloc_lock_release calls atomic_store"
        want "$D/pa.out" lock_rt 1 "L aarch64: the lock taken and given back"
    else
        echo "  SKIP: axes A3 and L's aarch64 half (aarch64 attribution) — no qemu-aarch64 on this host; A1 / A2 still ran"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    fi
fi

# ── X1: x86_64 ────────────────────────────────────────────────────────────────────────
( cd "$ROOT" && "$CC" < "$D/probe.cyr" > "$D/px" 2> "$D/px.err" ) \
    || bad "X1: the probe did not compile for x86_64: $(grep -m1 '^error' "$D/px.err")"
if [ -s "$D/px" ]; then
    chmod +x "$D/px"
    rc=0; timeout 60 "$D/px" > "$D/px.out" 2>&1 || rc=$?
    [ "$rc" = 0 ] || bad "X1: the x86_64 probe exited $rc: $(head -c 200 "$D/px.out")"
    want "$D/px.out" ordered 1 "X1 (fns in source order)"
    want "$D/px.out" mfence_new 0 "X1 neither fn holds an mfence"
    want "$D/px.out" fcall_x86_new 0 "X1 neither fn calls atomic_fence"
    want "$D/px.out" mfence_fence 1 "X1 calibration (atomic_fence's own mfence)"
    want "$D/px.out" fcall_x86_calib 1 "X1 calibration (_calib's call atomic_fence)"
    want "$D/px.out" rt 42 "X1 the filed writer / reader round trip"
    want "$D/px.out" rt2 42 "X1 atomic_load_acquire of the payload"
    want "$D/px.out" lordered 1 "L x86_64 (the lock's fns in source order, after atomic_cas)"
    want "$D/px.out" fcall_x86_acq 0 "L x86_64: _alloc_lock_acquire calls atomic_fence (lock cmpxchg is the barrier)"
    want "$D/px.out" fcall_x86_rel 0 "L x86_64: _alloc_lock_release calls atomic_fence (a plain store is a release under TSO)"
    want "$D/px.out" mfence_lock 0 "L x86_64: the lock holds an mfence"
    want "$D/px.out" cas_x86_acq 1 "L x86_64: _alloc_lock_acquire calls atomic_cas"
    want "$D/px.out" store_x86_rel 1 "L x86_64: _alloc_lock_release calls atomic_store"
    want "$D/px.out" lock_rt 1 "L x86_64: the lock taken and given back"
else
    bad "X1: no x86_64 probe binary"
fi

# ── S: the two in-tree halves ─────────────────────────────────────────────────────────
# body FILE FN — the fn's lines, from `fn FN(` to the first line that is exactly `}`.
body() { awk -v f="fn $2(" 'index($0, f) == 1 { on = 1 } on { print } on && /^}$/ { exit }' "$ROOT/$1"; }
body lib/freelist.cyr _fl_lock_release > "$D/fl"
[ -s "$D/fl" ] || bad "S: lib/freelist.cyr has no _fl_lock_release"
grep -q 'atomic_store_release(&_fl_lock, 0);' "$D/fl" || bad "S: _fl_lock_release does not release with atomic_store_release(&_fl_lock, 0)"
grep -q 'atomic_fence()' "$D/fl" && bad "S: _fl_lock_release still calls atomic_fence()"
body lib/tls_native_hs12.cyr _tn_ca_load_into > "$D/tn"
[ -s "$D/tn" ] || bad "S: lib/tls_native_hs12.cyr has no _tn_ca_load_into"
grep -q 'atomic_store_release(st, 2);' "$D/tn" || bad "S: _tn_ca_load_into does not publish with atomic_store_release(st, 2)"
nacq=$(grep -c 'atomic_load_acquire(st)' "$D/tn" || true)
[ "$nacq" = 2 ] || bad "S: _tn_ca_load_into reads the state with atomic_load_acquire $nacq time(s), want 2 (the first read and the loop's)"
grep -q 'atomic_load(st)' "$D/tn" && bad "S: _tn_ca_load_into still reads the state with a plain atomic_load"
grep -q 'atomic_fence()' "$D/tn" && bad "S: _tn_ca_load_into still calls atomic_fence()"

# ── L (source): the form 6.8.1's fail-closed sweep keeps ──────────────────────────────────
# depth FILE TEXT — the #if nesting depth at the first line of FILE holding TEXT (empty: none).
depth() { awk -v t="$2" 'index($0, t) && !done { print d + 0; done = 1 } /^[ \t]*#if/ { d++ } /^[ \t]*#endif/ { d-- }' "$1"; }
body lib/alloc.cyr _alloc_lock_acquire > "$D/aq"
body lib/alloc.cyr _alloc_lock_release > "$D/rl"
[ "$(depth "$D/aq" 'while (atomic_cas(&_alloc_lock, 0, 1) == 0) { }')" = 0 ] \
    || bad "L source: _alloc_lock_acquire's spin is not outside every #if (a target outside the ladder would get no lock)"
[ "$(depth "$D/rl" 'atomic_store(&_alloc_lock, 0);')" = 0 ] \
    || bad "L source: _alloc_lock_release's store is not outside every #if (a target outside the ladder would never free the lock)"
for f in aq:_alloc_lock_acquire rl:_alloc_lock_release; do
    n=$(grep -c 'atomic_fence()' "$D/${f%%:*}" || true)
    g=$(grep -B1 'atomic_fence()' "$D/${f%%:*}" | grep -c '^ *#ifndef CYRIUS_ARCH_X86$' || true)
    [ "$n" = 1 ] && [ "$g" = 1 ] || bad "L source: ${f##*:}'s atomic_fence() is not one call alone under \`#ifndef CYRIUS_ARCH_X86\` ($n call(s), $g so guarded)"
done

# ── D: the documented ordering ─────────────────────────────────────────────────────────
# 6.7.20 (met beside the issue): atomic_cas's comment said "Full memory barrier on both arches" and
# docs/stdlib-reference.md said "full memory barrier" for atomic_cas and atomic_fetch_add, while the
# header (and the bodies: ldaxr / stlxr) give ACQUIRE-RELEASE on aarch64 — a reader trusting the
# row would skip the atomic_fence() a full barrier needs there.
grep -B4 '^fn atomic_cas(' "$ROOT/lib/atomic.cyr" | grep -qi 'full memory' \
    && bad "D: atomic_cas's comment claims a full memory barrier (aarch64 is acquire-release)"
grep -E '^\| `atomic_(cas|fetch_add)`' "$ROOT/docs/stdlib-reference.md" > "$D/rows" || true
[ "$(wc -l < "$D/rows" | tr -d ' ')" = 2 ] || bad "D: docs/stdlib-reference.md has no atomic_cas / atomic_fetch_add rows"
grep -qi 'full memory barrier)' "$D/rows" && bad "D: docs/stdlib-reference.md calls atomic_cas / atomic_fetch_add a full memory barrier (aarch64 is acquire-release)"
grep -c 'Acquire-release on aarch64' "$D/rows" | grep -qx 2 || bad "D: the atomic_cas / atomic_fetch_add rows do not name aarch64's acquire-release ordering"

[ "$fail" = 0 ] || exit 1
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME — atomic_load_acquire / atomic_store_release are ldar / stlr on aarch64 (ELF + Mach-O), carry no fence on x86_64, the freelist / tls fenced halves use them, and atomic_cas / atomic_fetch_add are documented acquire-release on aarch64 (6.7.20); the allocator lock has no fence on x86_64 and one in each half on aarch64 (6.8.0)"
