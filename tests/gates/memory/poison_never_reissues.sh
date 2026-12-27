#!/bin/sh
# poison_never_reissues.sh - 6.8.5. In poison mode no address gets a second owner, so a stale pointer is found where it
# is used (issues/archived/2026-12-25-poison-mode-hands-an-address-to-a-second-owner.md).
#
# WHY. fl_free and the next fl_alloc, fl_free of a block past 4,096 bytes, and alloc_reset() each gave an address a new
# owner. The stale pointer then read the owner's value and wrote into it, and poison_sweep() answered 0. Three released
# bugs passed the mode that way (getenv, regex_match: 6.7.18; pwd_getpwnam: 6.8.0).
#
# ROWS
#   issue       the issue's program, as filed, ends with exit 86 at the reset, and neither freed block came back: here,
#               on aarch64 and riscv64 under qemu, on Windows under wine
#   crossos     tests/tcyr/crossos/poison_no_second_owner.tcyr (it says what each target does) on every target this box
#               runs, agnos on the fake kernel and cx included; the five hosts run it in the release gate
#   scope       tests/tcyr/crossos/poison_arena_in_a_scope.tcyr on the same targets, with the flag and without it: an arena
#               of an alloc_push scope lives as long in the mode as in a plain build. `filed`: the program as it was
#               filed, exit 0 both ways. `refused`: when the kernel has no memory for a block with redzones, the arena
#               serves its chunk's own bytes, for a plain build is given them. `no freelist`: the same in a program that
#               does not include lib/freelist.cyr, and one line says that there are no redzones. `came back`: an arena of
#               the heap stands where an older one stood, whose addresses went back to the kernel, and its end is not
#               the older one's (on Windows a row of the file, with no limit needed)
#   report      a stale write into a waiting block is named with its request, once, and the exit code is 86; a walk that
#               stops at an overwritten header is named, a reset's as a reset's
#   class       the class of the three bugs: a module that keeps a heap block across a reset passes a plain build and
#               fails in the mode, by a signal where the page is closed, by exit 86 where it is filled
#   memory      10,000 rounds of 20 x alloc(100) and a reset peak under 16 MB; three rounds that each leave 70 mappings
#               of 16 MB, more than the table of them holds, peak under 600 MB (two huge pages of each are touched, and
#               filled they would be 1.1 GB); on agnos the large blocks that wait hold 16 MB of mappings, however small
#   address     under a limit on the address space no alloc() and no fl_alloc that a plain build is given is refused for
#               want of what the mode has closed, wherever that is: it goes back, and one line says so. (A mapping that
#               another module makes itself, a thread's stack or lib/mmap.cyr's, can be refused.) `resets`: in the
#               mappings the heap has left and in the queue; `queue` and `table`: forgotten by either; `start`: at the
#               start of the mapping the heap stands in; `rest`: behind it; `less`: less than the request; `small`: no
#               arena, and the small blocks that wait must do
#   refused     a kernel that refuses to close: one line for all the resets, and the heap is filled and listed, so a sweep
#               finds the write; the large blocks that wait filled past their limit leave the queue, and no small one with
#               them
#   fuzz        `cyrius fuzz --poison` names the signal and the likely cause, in both legs of =ab too; a harness that
#               only exits has neither; with --win the banner says filled, not closed, whatever this host does
# mutant: pages_not_closed lib/poison.cyr _poison_close "    #ifdef CYRIUS_TARGET_LINUX\n" => "    #ifdef CYRIUS_TARGET_LINUX\n    return 1;\n" -> "class: x86: a kept block"
# mutant: heap_rewound lib/poison.cyr _poison_retire "    return to;\n" => "    return lo;\n" -> "crossos: x86"
# mutant: no_look_before_the_reset lib/poison.cyr _poison_kill_epoch "            if (gone == 1) {\n                _poison_check_bump(b);\n" => "            if (gone == 1) {\n" -> "issue: x86"
# mutant: queue_of_length_0 lib/poison.cyr - "var _poison_fq_max = 4096;" => "var _poison_fq_max = 0;" -> "issue: x86"
# mutant: sweep_skips_the_queue lib/poison.cyr poison_sweep "    n = n + _poison_fq_sweep();\n" => "" -> "report: a write"
# mutant: reset_called_a_sweep lib/poison.cyr _poison_kill_epoch "            _poison_in_reset = 1;\n" => "" -> "report: a reset"
# mutant: wrappers_block_filled lib/poison.cyr _poison_kill_epoch "if (((meta >> 52) & 1) == 1) { gone = closes; }" => "gone = closes;" -> "crossos: agnos"
# mutant: spill_chunk_dropped lib/alloc_windows.cyr alloc_reset "        _heap_base = _heap_spill_base;\n        _heap_ptr = _heap_spill_ptr;\n        _heap_end = _heap_spill_end;\n" => "" -> "crossos: win"
# mutant: count_stands_still lib/poison.cyr _poison_retire "    _poison_gen = _poison_gen + 1; " => "    " -> "crossos: x86"
# mutant: turn_unlocked lib/freelist.cyr _fl_turn "    if (_threads_active != 0) { _poison_lock_acquire(); }\n    var e" => "    var e" -> "crossos: x86"
# mutant: nothing_given_back lib/poison.cyr _poison_give_back "    if (n > 0) { return 1; }\n" => "" -> "address: resets"
# mutant: queue_forgets lib/freelist.cyr _fl_leave "_poison_gone_add(blk, blk + len);" => "" -> "address: queue"
# mutant: table_forgets lib/poison.cyr _poison_left "if (_poison_refused == 0) { _poison_gone_add(_poison_ch[0], _poison_ch[1]); }" => "" -> "address: table"
# mutant: start_kept lib/poison.cyr _poison_give_back "var n = _poison_starts_free();" => "var n = 0;" -> "address: start"
# mutant: start_given_back_twice lib/poison.cyr _poison_starts_free "        _poison_cur = _heap_base;\n" => "" -> "crossos: x86"
# mutant: rest_kept lib/poison.cyr _poison_give_back "        _poison_rest_free();\n" => "" -> "address: rest"
# mutant: given_back_when_enough lib/poison.cyr _poison_give_back "    if (n > 0) { return 1; }\n" => "    if (n >= size) { return 1; }\n" -> "address: less"
# mutant: small_ones_wait_on lib/freelist.cyr fl_alloc "if (_fl_all_leave() == 1) { return fl_alloc(size); }" => "" -> "address: small"
# mutant: gone_not_merged lib/poison.cyr _poison_gone_add "if (a == hi || b == lo) {" => "if (a == b) {" -> "address: queue"
# mutant: refused_and_unlisted lib/poison.cyr _poison_span_end "        return _poison_span_dead(lo, hi);\n    }\n    if" => "        return 0;\n    }\n    if" -> "refused: a sweep"
# mutant: refusal_said_each_time lib/poison.cyr _poison_span_end "if (_poison_refused == 0) {" => "if (_poison_refused >= 0) {" -> "refused: a sweep or the line"
# mutant: large_block_unmapped lib/freelist.cyr _fl_free_poisoned "if (_fl_big_wait(blk, cls, cls, _FL_PHDR + _POISON_RZ) == 1) { return 0; }" => "" -> "issue: x86"
# mutant: dead_memory_unbounded lib/poison.cyr _poison_ch_limit "if (held > _POISON_KEEP)" => "if (held < 0)" -> "crossos: win"
# mutant: small_ones_pushed_out lib/poison.cyr _poison_fq_over "r = _poison_fq_pop_large(out);" => "r = _poison_fq_pop(out);" -> "crossos: win"
# mutant: agnos_step_4k lib/poison.cyr _poison_map_step "return AGNOS_CHUNK;" => "return 4096;" -> "memory: agnos"
# mutant: scope_from_the_heap lib/poison.cyr _poison_arena_take "        if (gen < 0) { return _poison_own_take(a, r, req); }\n" => "" -> "scope: filed: x86"
# mutant: heap_chunk_unseen lib/poison.cyr _poison_in_heap "    if (p >= _heap_base && p < _heap_end) { r = 1; }\n" => "" -> "scope: x86, with the flag"
# mutant: left_mapping_unseen lib/poison.cyr _poison_in_heap "while (i < _poison_ch_n) {" => "while (i < 0) {" -> "scope: x86, with the flag"
# mutant: inner_arena_outlives lib/poison.cyr _poison_arena_quarantine "        out = _poison_rec_inside(b, out);\n" => "" -> "scope: x86, with the flag"
# mutant: second_scope_in_outlives lib/poison.cyr _poison_rec_take "else { out = _poison_rec_inside(b, out); }" => "" -> "scope: x86, with the flag"
# mutant: issued_again_unseen lib/alloc.cyr _alloc_scoped "if (p != 0 && _poison_recs != 0) { _poison_issued(p, size); }" => "" -> "scope: x86, with the flag"
# mutant: new_arena_ends_the_old lib/poison.cyr _poison_issued "{ store64(r + 8, 0); }" => "{ }" -> "scope: x86, with the flag"
# mutant: sweep_skips_a_scope lib/poison.cyr poison_sweep "    n = n + _poison_rec_sweep();\n" => "" -> "scope: x86, with the flag"
# mutant: no_look_at_the_one_before lib/poison.cyr _poison_own_take "    if (h != 0) { _poison_check_bump(h); }  " => "  " -> "scope: x86, with the flag"
# mutant: fill_left_in_a_block lib/poison.cyr _poison_own_take "    _poison_set(u, req, 0);\n" => "" -> "scope: x86, with the flag"
# mutant: read_after_the_reset lib/poison.cyr _poison_rec_take "            if (gone) { b = 0; }\n" => "" -> "scope: x86, with the flag"
# mutant: records_pile_up lib/poison.cyr _poison_rec_take "if (gone || " => "if (" -> "scope: x86, with the flag"
# mutant: block_never_freed lib/poison.cyr _poison_rec_free "        fncall2(_poison_lent, 0, out);\n" => "" -> "scope: x86, with the flag"
# mutant: counted_by_fl_fail_after lib/freelist.cyr _fl_for_poison "    _fl_fail_on = 0;\n" => "" -> "scope: x86, with the flag"
# mutant: spilled_to_the_heap lib/poison.cyr _poison_block "    if (kind == 1 && _alloc_routes() == 1) { return alloc(n); } " => "    " -> "scope: agnos, with the flag"
# mutant: refused_with_the_block lib/poison.cyr _poison_own_take "        return load64(a + 8) - ((req + 7) & (0 - 8));\n" => "        return 0;\n" -> "scope: refused"
# mutant: lost_redzones_unsaid lib/poison.cyr _poison_own_take "if (_poison_lent == 0 && " => "if (_poison_lent == 1 && " -> "scope: no freelist"
# mutant: freed_buffer_unseen lib/freelist.cyr _fl_free_poisoned "    _poison_issued(ptr, load64(blk + 32) & 0xFFFFFFFFFFFF); " => "    " -> "scope: x86, with the flag"
# mutant: freed_plain_unseen lib/freelist.cyr fl_free "    _poison_issued(ptr, 16 << cls);\n" => "" -> "scope: x86, with the flag"
# mutant: freed_plain_large_unseen lib/freelist.cyr fl_free "        _poison_issued(ptr, cls - 16); " => "        " -> "scope: x86, with the flag"
# mutant: poison_free_unseen lib/poison.cyr poison_free "    if (dead == 0 && _poison_meta_ok(meta) == 1) { _poison_issued(p, meta & 0xFFFFFFFFFFFF); }\n" => "" -> "scope: x86, with the flag"
# mutant: heap_header_came_back lib/poison.cyr _poison_arena_new "    if (routed == 0) { _poison_issued(a, 72); } " => "    " -> "scope: came back"
# mutant: heap_header_came_back_win lib/poison.cyr _poison_arena_new "    if (routed == 0) { _poison_issued(a, 72); } " => "    " -> "scope: win, with the flag"
# mutant: own_blocks_counted lib/freelist.cyr fl_live_count "    n = n - _fl_own_n;\n" => "" -> "scope: x86, with the flag"
# mutant: forgotten_and_unread lib/poison.cyr _poison_rec "if (load64(r + 32) >= 0 && load64(r + 32) != _poison_gen) {" => "if (0 == 1) {" -> "scope: x86, with the flag"
# mutant: first_bytes_only lib/poison.cyr _poison_rec_inside "b + _poison_bump_total(load64(b + 8) & 0xFFFFFFFFFFFF)" => "b + 128" -> "scope: x86, with the flag"
# mutant: link_followed_at_the_end lib/poison.cyr _poison_rec_take "if (_poison_kill(b) < 0) { nx = 0; } " => "if (_poison_kill(b) < 0) { } " -> "scope: x86, with the flag"
# mutant: link_followed_by_a_sweep lib/poison.cyr _poison_rec_sweep "            if (bad < 0) { b = 0; }\n" => "" -> "scope: x86, with the flag"
# mutant: banner_by_host cbt/commands/fuzz.cyr _fuzz_fills "    return _win_target;\n" => "    return 0;\n" -> "fuzz: --win"
# mutant: signal_unnamed cbt/commands/fuzz.cyr _fuzz_run_one "_fuzz_leg_end(ec, _run_last_signal);" => "" -> "fuzz: --poison"
# CHANGELOG [6.8.5]
set -u
unset CYRIUS_POISON
G=poison_never_reissues
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$T/wp"; export WINEPREFIX="$WP"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
NOTRUN=""

# make <driver> <tree holding lib/> <source> <out>
make() {
    ( cd "$2" && "$T/$1" < "$3" > "$4" 2> "$4.err" ) && [ -s "$4" ] || { : > "$4.out"; return 1; }
    chmod +x "$4"
}
# go <driver> <program>: its exit code in RC, its output in <program>.out
go() { RC=0; ( cd "$T" && drv_run "$1" "$T" "$2" ) > "$2.out" 2>&1 < /dev/null || RC=$?; tr -d '\r' < "$2.out" | sed '/^wine: created the configuration directory/d' > "$2.o"; mv "$2.o" "$2.out"; }

LEGS=""
for d in $(drv_distinct target); do
    rc=0; drv_leg "$d" "$T" || rc=$?
    case $rc in
        0) LEGS="$LEGS $d" ;;
        77) NOTRUN="$NOTRUN; not run: $(drv "$d" label) ($DRV_WHY)" ;;
        *) bad "$(drv "$d" label): $DRV_WHY" ;;
    esac
done

# ── issue ────────────────────────────────────────────────────────────────────────────────────
cat > "$T/issue.cyr" <<'E'
#define CYRIUS_POISON
include "lib/freelist.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
fn say(n: i64, s: cstring): i64 { fmt_int(n); println(s); return 0; }
fn main(): i64 {
    alloc_init();
    var p = fl_alloc(100);
    fl_free(p);
    var q = fl_alloc(100);
    store64(q, 22);
    say(p == q, " 1: the freed block has a second owner");
    say(load64(p), " read through the stale pointer: the new owner's value");
    store64(p, 33);
    say(load64(q), " the new owner's value after a stale write");
    var big = fl_alloc(8000);
    fl_free(big);
    say(big == fl_alloc(8000), " 2: so has a block past 4,096 bytes");
    var a = alloc(16);
    alloc(16);
    store8(a + 16, 1);                 # a byte past `a`, which is no longer the newest block
    alloc_reset();
    var n = alloc(16);
    store64(n, 88);
    say(a == n, " 3: so has a block from before alloc_reset()");
    store64(a, 99);
    say(load64(n), " the new owner's value after a stale write");
    say(poison_sweep(), " bad blocks the sweep finds");
    say(poison_violations(), " detections, the byte past `a` included");
    return 0;
}
var r = main();
sys_exit(r);
E
cat > "$T/issue.want" <<'E'
0 1: the freed block has a second owner
22 the new owner's value after a stale write
0 2: so has a block past 4,096 bytes
E
for d in $LEGS; do
    l=$(drv "$d" label)
    [ "$l" != cx ] || continue               # no fl_alloc, and the heap is rewound (crossos says so)
    make "$d" "$ROOT" "$T/issue.cyr" "$T/issue.$l" || { bad "issue: $l: no build: $(grep -a -m1 '^error' "$T/issue.$l.err")"; continue; }
    go "$d" "$T/issue.$l"
    if [ "$RC" = 86 ] && grep -v 'through the stale pointer\|^poison:' "$T/issue.$l.out" | cmp -s - "$T/issue.want" \
        && [ "$(grep -c '^poison: redzone overwrite .* alloc block .*(16 bytes): 1 byte(s) changed \[trailing\]$' "$T/issue.$l.out" || true)" = 1 ]; then
        ok "issue: $l: exit 86 at the reset, and no block came back"
    else bad "issue: $l: exit $RC (want 86 and two blocks that did not come back): $(tr '\n' '|' < "$T/issue.$l.out" | cut -c1-400)"; fi
done

# ── crossos, scope ───────────────────────────────────────────────────────────────────────────
F=tests/tcyr/crossos/poison_no_second_owner.tcyr
FS=tests/tcyr/crossos/poison_arena_in_a_scope.tcyr
sed '1{/^#define CYRIUS_POISON$/d;}' "$FS" > "$T/plain.tcyr"
# crossed <row> <exit code> <output> <floor>
crossed() {
    n=$(sed -n 's/^\([0-9]*\) passed, 0 failed ([0-9]* total)$/\1/p' "$3" | tail -1)
    if [ "$2" = 0 ] && [ "${n:-0}" -ge "$4" ]; then ok "$1: $n passed"
    else bad "$1: exit $2, ${n:-no} passed (floor $4): $(grep -a 'FAIL' "$3" | head -3 | tr '\n' '|' | cut -c1-300)"; fi
}
# cross <driver> <label> <row> <source> <name> <floor>: built for that target and run
cross() {
    make "$1" "$ROOT" "$4" "$T/$5.$2" || { bad "$3: no build: $(grep -a -m1 '^error' "$T/$5.$2.err")"; return 0; }
    go "$1" "$T/$5.$2"
    crossed "$3" "$RC" "$T/$5.$2.out" "$6"
}
for d in $LEGS; do
    l=$(drv "$d" label)
    r=60; s=410; p=235; [ "$l" != cx ] || { r=14; s=80; p=80; }
    cross "$d" "$l" "crossos: $l" "$ROOT/$F" rows "$r"
    cross "$d" "$l" "scope: $l, with the flag" "$ROOT/$FS" scope "$s"
    cross "$d" "$l" "scope: $l, without it" "$T/plain.tcyr" plain "$p"
done
# agcross <row> <source> <name> <floor>: the same on the fake agnos kernel
agcross() {
    CYRIUS_TARGET_AGNOS=1 "$CC" < "$2" > "$T/$3" 2> "$T/$3.err" && [ -s "$T/$3" ] || { bad "$1: no build: $(grep -a -m1 '^error' "$T/$3.err")"; return 0; }
    chmod +x "$T/$3"
    timeout 120 "$T/sct" "$T/$3" cli > "$T/$3.log" 2>&1 3> "$T/$3.out" < /dev/null || true
    if ! grep -q '^sc ' "$T/$3.log"; then NOTRUN="$NOTRUN; not run: $1 (the fake kernel traced nothing: is ptrace refused here?)"
    else crossed "$1" "$(sed -n '$s/^exit \([0-9]*\).*/\1/p' "$T/$3.log")" "$T/$3.out" "$4"; fi
}
if "$CC" < tests/fixtures/agnos_sctrace.cyr > "$T/sct" 2> "$T/sct.err" && [ -s "$T/sct" ]; then
    chmod +x "$T/sct"
    agcross "crossos: agnos" "$F" ag 60
    agcross "scope: agnos, with the flag" "$FS" ags 405
    agcross "scope: agnos, without it" "$T/plain.tcyr" agp 235
else bad "crossos: agnos: the fake kernel does not build: $(grep -a -m1 '^error' "$T/sct.err")"; fi

cat > "$T/filed.cyr" <<'E'
# cyrius alone: an arena made in a scope over fl_allocator(), no thread, alloc_reset(), then a read
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/freelist.cyr"
include "lib/string.cyr"
fn main(): i64 {
    alloc_init();
    alloc_push(fl_allocator());
    var a = arena_new(4096);
    var p = arena_alloc(a, 64);
    alloc_pop();
    store64(p, 42);
    alloc_reset();
    if (load64(p) == 42) { println("the block is as it was"); return 0; }
    println("the block was taken");
    return 1;
}
sys_exit(main());
E
{ echo '#define CYRIUS_POISON'; cat "$T/filed.cyr"; } > "$T/filedp.cyr"
for d in $LEGS; do
    l=$(drv "$d" label)
    [ "$l" != cx ] || continue               # no fl_alloc
    make "$d" "$ROOT" "$T/filed.cyr" "$T/filed.$l" && go "$d" "$T/filed.$l" || RC=none
    a=$RC
    make "$d" "$ROOT" "$T/filedp.cyr" "$T/filedp.$l" && go "$d" "$T/filedp.$l" || RC=none
    if [ "$a" = 0 ] && [ "$RC" = 0 ] && cmp -s "$T/filed.$l.out" "$T/filedp.$l.out"; then ok "scope: filed: $l: exit 0 and the same line, with the flag and without it"
    else bad "scope: filed: $l: plain exit $a, poison exit $RC (want 0 and 0): $(head -2 "$T/filedp.$l.out" 2> /dev/null)"; fi
done
# 4 MB in one chunk, and then nothing is left to map: 40,000 blocks of 100 bytes are a plain build's, each its own.
cat > "$T/none.cyr" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
alloc_push(fl_allocator());
var a = arena_new(4194304);
alloc_pop();
var n = 1048576;
while (n >= 16) {
    while (fl_alloc(n) != 0) { }
    n = n / 2;
}
var last = 0;
var i = 0;
while (i < 40000) {
    var p = arena_alloc(a, 100);
    if (p == 0) { sys_exit(1); }
    store64(p, i);
    if (last != 0 && load64(last) != i - 1) { sys_exit(2); }
    store64(p + 92, i);
    last = p;
    i = i + 1;
}
if (arena_used(a) != 4160000) { sys_exit(3); }
sys_exit(poison_sweep());
E
{ echo '#define CYRIUS_POISON'; cat "$T/none.cyr"; } > "$T/nonep.cyr"
a=none; b=none
if make main "$ROOT" "$T/none.cyr" "$T/none" && make main "$ROOT" "$T/nonep.cyr" "$T/nonep"; then
    a=0; ( ulimit -v 60000; exec "$T/none" ) > "$T/none.out" 2>&1 || a=$?
    b=0; ( ulimit -v 60000; exec "$T/nonep" ) > "$T/nonep.out" 2>&1 || b=$?
fi
if [ "$a" = 0 ] && [ "$b" = 0 ]; then ok "scope: refused: 40,000 blocks out of a chunk when no memory is left, as without the mode"
else bad "scope: refused: plain exit $a, poison exit $b (want 0 and 0; 1 a refused request, 2 two blocks in one place, 3 the count): $(head -2 "$T/nonep.out" 2> /dev/null)"; fi

# The closed addresses go back under a limit, so a later arena's header stands where an older one's did. The older ones
# grew in a scope over fl_allocator(), and what they hold there is not the new one's to end.
cat > "$T/back.cyr" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
var keep: i64[20];
var r = 0;
while (r < 40) {
    var a = arena_new_growable(64);
    alloc_push(fl_allocator());
    var p = arena_alloc(a, 1000);
    alloc_pop();
    store64(p, 1000 + r);
    if (r < 20) { keep[r] = p; } else { arena_free(a); }
    if (alloc(0xF00000) == 0) { sys_exit(100); }
    alloc_reset();
    r = r + 1;
}
var lost = 0;
r = 0;
while (r < 20) {
    if (load64(keep[r]) != 1000 + r) { lost = lost + 1; }
    r = r + 1;
}
sys_exit(lost + poison_sweep());
E
{ echo '#define CYRIUS_POISON'; cat "$T/back.cyr"; } > "$T/backp.cyr"
a=none; b=none
if make main "$ROOT" "$T/back.cyr" "$T/back" && make main "$ROOT" "$T/backp.cyr" "$T/backp"; then
    a=0; ( ulimit -v 200000; exec "$T/back" ) > "$T/back.out" 2>&1 || a=$?
    b=0; ( ulimit -v 200000; exec "$T/backp" ) > "$T/backp.out" 2>&1 || b=$?
fi
if [ "$a" = 0 ] && [ "$b" = 0 ] && [ "$(grep -c '^poison: the kernel refused a mapping .* may be issued again$' "$T/backp.out")" = 1 ]; then
    ok "scope: came back: 20 arenas of the heap at the addresses of older ones, and no block of those is lost"
else bad "scope: came back: plain exit $a, poison exit $b (want 0 and 0; up to 20 the blocks that were lost, 100 a refused request) and one line that addresses went back: $(head -2 "$T/backp.out" 2> /dev/null)"; fi

cat > "$T/nofl.cyr" <<'E'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
var _sb: i64[2048];
var _at = 0;
fn _al(st, n): i64 {
    var p = &_sb + _at;
    if (_at + n > 16384) { return 0; }
    _at = _at + ((n + 7) & (0 - 8));
    return p;
}
fn _re(st, op, os, ns): i64 { return 0; }
fn _fr(st, p): i64 { return 0; }
fn _rs(st): i64 { _at = 0; return 0; }
alloc_push(allocator_new(&_al, &_re, &_fr, &_rs, 0));
var a = arena_new(4096);
alloc_pop();
var p = arena_alloc(a, 60);
var q = arena_alloc(a, 60);
store64(p, 42);
store64(q, 43);
alloc_reset();
store64(alloc(4000), 1);
if (load64(p) != 42 || load64(q) != 43) { sys_exit(1); }
arena_reset(a);
if (arena_alloc(a, 4096) == 0) { sys_exit(2); }
if (arena_alloc(a, 1) != 0) { sys_exit(3); }
arena_free(a);
sys_exit(0);
E
{ echo '#define CYRIUS_POISON'; cat "$T/nofl.cyr"; } > "$T/noflp.cyr"
make main "$ROOT" "$T/nofl.cyr" "$T/nofl" && go main "$T/nofl" || RC=none
a=$RC
make main "$ROOT" "$T/noflp.cyr" "$T/noflp" && go main "$T/noflp" || RC=none
if [ "$a" = 0 ] && [ "$RC" = 0 ] && [ "$(cat "$T/noflp.out")" = "poison: no redzones for the arenas of an alloc_push scope: lib/freelist.cyr is not included" ]; then
    ok "scope: no freelist: the arena lives as in a plain build, and one line says that it has no redzones"
else bad "scope: no freelist: plain exit $a, poison exit $RC (want 0 and 0; 1 a lost block, 2 and 3 the count), and one line: $(head -2 "$T/noflp.out" 2> /dev/null)"; fi

# ── report ───────────────────────────────────────────────────────────────────────────────────
cat > "$T/report.cyr" <<'E'
#define CYRIUS_POISON
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
var p = fl_alloc(100);
fl_free(p);
store64(p + 8, 1);
poison_sweep();
sys_exit(0);
E
make main "$ROOT" "$T/report.cyr" "$T/report" && go main "$T/report" || RC=none
if [ "$RC" = 86 ] && [ "$(grep -c . "$T/report.out")" = 1 ] \
    && grep -q '^poison: redzone overwrite — fl block 0x[0-9a-f]* (100 bytes): 8 byte(s) changed \[after-free\]$' "$T/report.out"; then
    ok "report: a write into a waiting block is named with its request, exit 86"
else bad "report: a write into a waiting block: exit $RC (want 86 and one [after-free] line): $(head -2 "$T/report.out")"; fi

# A header that something wrote over ends the reset's walk, as it ends a sweep's, and the line names the walk.
for w in reset sweep; do
    c="alloc_reset();"; [ "$w" = reset ] || c="poison_sweep();"
    cat > "$T/stop.cyr" <<E
#define CYRIUS_POISON
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
poison_trap_set(0);
alloc(16);
var a = alloc(16);
alloc(16);
store64(a - 48, 0x4141414141414141);
$c
sys_exit(poison_violations());
E
    make main "$ROOT" "$T/stop.cyr" "$T/stop" && go main "$T/stop" || RC=none
    if [ "$RC" = 1 ] && [ "$(grep -c "^poison: $w stopped at block 0x[0-9a-f]* (header overwritten): 1 older block(s) not checked\$" "$T/stop.out")" = 1 ] \
        && [ "$(grep -c . "$T/stop.out")" = 2 ]; then ok "report: a $w that stops at an overwritten header says that it was a $w"
    else bad "report: a $w that stops at an overwritten header: exit $RC (want 1 detection, a [header] line and the $w's own): $(tr '\n' '|' < "$T/stop.out" | cut -c1-300)"; fi
done

# ── class ────────────────────────────────────────────────────────────────────────────────────
cat > "$T/keeps.cyr" <<'E'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/assert.cyr"
var _table = 0;                        # the bug: alloc_reset() takes the block, and the module keeps its address
fn count(): i64 {
    if (_table == 0) { _table = alloc(64); }
    store64(_table, load64(_table) + 1);
    return 1;
}
alloc_init();
count();
alloc_reset();
var mine = alloc(16);
store64(mine + 8, 90);
assert_eq(count(), 1, "the module answers");
assert_eq(load64(mine + 8), 90, "the program's own word");
var r = assert_summary();
sys_exit(r);
E
for d in $LEGS; do
    l=$(drv "$d" label)
    case $l in x86 | win) ;; *) continue ;; esac
    { echo '#define CYRIUS_POISON'; cat "$T/keeps.cyr"; } > "$T/keepsp.cyr"
    make "$d" "$ROOT" "$T/keeps.cyr" "$T/keeps.$l" && go "$d" "$T/keeps.$l" || RC=none
    a=$RC
    make "$d" "$ROOT" "$T/keepsp.cyr" "$T/keepsp.$l" && go "$d" "$T/keepsp.$l" || RC=none
    want=139; [ "$l" != win ] || want=86
    if [ "$a" = 0 ] && [ "$RC" = "$want" ]; then ok "class: $l: a kept block passes a plain build, and is exit $want in the mode"
    else bad "class: $l: a kept block: plain exit $a (want 0), poison exit $RC (want $want): $(head -2 "$T/keepsp.$l.out")"; fi
done

# ── memory ───────────────────────────────────────────────────────────────────────────────────
cat > "$T/memory.cyr" <<'E'
#define CYRIUS_POISON
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
alloc_init();
var i = 0;
while (i < 10000) {
    var k = 0;
    while (k < 20) { store64(alloc(100), 1); k = k + 1; }
    alloc_reset();
    i = i + 1;
}
var b = alloc(65536);
var n = file_read_all("/proc/self/status", b, 65535);
if (n > 0) { sys_write(1, b, n); }
sys_exit(0);
E
make main "$ROOT" "$T/memory.cyr" "$T/memory" && go main "$T/memory" || RC=none
KB=$(sed -n 's/^VmHWM:[^0-9]*\([0-9]*\) kB$/\1/p' "$T/memory.out")
if [ "$RC" = 0 ] && [ "${KB:-0}" -gt 0 ] && [ "$KB" -lt 16384 ]; then ok "memory: 10,000 resets peak at $KB kB"
else bad "memory: 10,000 resets: exit $RC, a peak of ${KB:-no} kB (want under 16384)"; fi

cat > "$T/many.cyr" <<'E'
#define CYRIUS_POISON
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
_linux_grain = _LINUX_CHUNK_SMALL;      # mappings of 16 MB: a fault here fills 1 GB, not 18
var r = 0;
while (r < 3) {
    var k = 0;
    while (k < 70) {
        var p = alloc(16000000);
        if (p == 0) { sys_exit(1); }
        store64(p, 1);
        k = k + 1;
    }
    alloc_reset();
    if (poison_sweep() != 0) { sys_exit(2); }
    r = r + 1;
}
var b = alloc(65536);
var n = file_read_all("/proc/self/status", b, 65535);
if (n > 0) { sys_write(1, b, n); }
sys_exit(0);
E
make main "$ROOT" "$T/many.cyr" "$T/many" && go main "$T/many" || RC=none
KB=$(sed -n 's/^VmHWM:[^0-9]*\([0-9]*\) kB$/\1/p' "$T/many.out")
if [ "$RC" = 0 ] && [ "${KB:-0}" -gt 0 ] && [ "$KB" -lt 600000 ]; then ok "memory: three rounds of 70 mappings peak at $KB kB"
else bad "memory: three rounds of 70 mappings: exit $RC (1 a refused request, 2 a false report), a peak of ${KB:-no} kB (want under 600000)"; fi

# agnos maps 2 MB at least, so a block of 8,000 bytes that waits holds that much. Counted from the calls the kernel got,
# not from the queue's own count: 16 MB of blocks, and 2 MB of the queue.
cat > "$T/agbig.cyr" <<'E'
#define CYRIUS_POISON
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
var i = 0;
while (i < 3000) {
    var b = fl_alloc(8000);
    if (b == 0) { sys_exit(2); }
    store64(b, 1);
    fl_free(b);
    i = i + 1;
}
sys_exit(poison_sweep());
E
if [ -s "$T/sct" ] && CYRIUS_TARGET_AGNOS=1 "$CC" < "$T/agbig.cyr" > "$T/agbig" 2> "$T/agbig.err" && [ -s "$T/agbig" ]; then
    chmod +x "$T/agbig"
    timeout 120 "$T/sct" "$T/agbig" cli > "$T/agbig.log" 2>&1 < /dev/null || true
    MM=$(grep -c '^sc 27 ' "$T/agbig.log" || true); MU=$(grep -c '^sc 28 ' "$T/agbig.log" || true)
    HELD=$(( 2 * (MM - MU) ))
    if ! grep -q '^sc ' "$T/agbig.log"; then NOTRUN="$NOTRUN; not run: memory on agnos (the fake kernel traced nothing: is ptrace refused here?)"
    elif grep -q '^exit 0 ' "$T/agbig.log" && [ "$MM" -gt 3000 ] && [ "$HELD" -gt 2 ] && [ "$HELD" -le 18 ]; then
        ok "memory: agnos: 3,000 freed blocks of 8,000 bytes keep $HELD MB"
    else bad "memory: agnos: 3,000 freed blocks of 8,000 bytes: $(tail -1 "$T/agbig.log"), $MM mappings and $MU given back, $HELD MB kept (want 18 at most)"; fi
else bad "memory: agnos: no build: $(grep -a -m1 '^error' "$T/agbig.err" 2> /dev/null)"; fi

# ── address ──────────────────────────────────────────────────────────────────────────────────
# room <name> <limit in KB> <what the one line is about> <text>: the program on stdin, plain and in the mode, with no
# more addresses than that
room() {
    cat > "$T/room.cyr"
    { echo '#define CYRIUS_POISON'; cat "$T/room.cyr"; } > "$T/roomp.cyr"
    a=none; b=none
    if make main "$ROOT" "$T/room.cyr" "$T/room" && make main "$ROOT" "$T/roomp.cyr" "$T/roomp"; then
        a=0; ( ulimit -v "$2"; exec "$T/room" ) > "$T/room.out" 2>&1 || a=$?
        b=0; ( ulimit -v "$2"; exec "$T/roomp" ) > "$T/roomp.out" 2>&1 || b=$?
    fi
    NL=$(grep -c "^poison: the kernel refused $3 ([0-9]* bytes): .* may be issued again\$" "$T/roomp.out" 2> /dev/null || true)
    if [ "$a" = 0 ] && [ "$b" = 0 ] && [ "$NL" = 1 ] && [ "$(grep -c . "$T/roomp.out")" = 1 ]; then ok "address: $1: $4: served, as without the mode, and one line"
    else bad "address: $1: $4: plain exit $a, poison exit $b (want 0 and 0; 1, 2 and 3 are a refused request), $NL line(s) of 1: $(head -2 "$T/roomp.out" 2> /dev/null)"; fi
}
room resets 400000 "a mapping" "20,000 resets, then 1,000 blocks of 8 MB" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
alloc_init();
var i = 0;
while (i < 20000) {
    var p = alloc(100);
    if (p == 0) { sys_exit(1); }
    store64(p, 1);
    alloc_reset();
    i = i + 1;
}
i = 0;
while (i < 1000) {
    var b = fl_alloc(8388608);
    if (b == 0) { sys_exit(2); }
    store64(b, 1);
    fl_free(b);
    i = i + 1;
}
sys_exit(poison_sweep());
E
room queue 400000 "a mapping" "100 MB after 100,000 blocks of 8,000 bytes, most of them out of the queue" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
alloc_init();
var i = 0;
while (i < 100000) {
    var b = fl_alloc(8000);
    if (b == 0) { sys_exit(1); }
    store64(b, 1);
    fl_free(b);
    i = i + 1;
}
var big = fl_alloc(100000000);
if (big == 0) { sys_exit(2); }
fl_free(big);
if (alloc(100000000) == 0) { sys_exit(3); }
sys_exit(poison_sweep());
E
room table 1600000 "a mapping" "1.3 GB after 90 mappings of the heap, more than its table holds" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
alloc_init();
_linux_grain = _LINUX_CHUNK_SMALL;
var i = 0;
while (i < 90) {
    var p = alloc(15000000);
    if (p == 0) { sys_exit(1); }
    store64(p, 1);
    alloc_reset();
    i = i + 1;
}
if (alloc(1300000000) == 0) { sys_exit(2); }
sys_exit(poison_sweep());
E
# 3,000 rounds close 187 MB at the start of the heap's 256 MB, 1,000 rounds 62: then the rest of it has to go back too.
for c in "start 3000" "rest 1000"; do
    room "${c% *}" 400000 "a mapping" "250 MB from the heap after ${c#* } resets" <<E
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
var i = 0;
while (i < ${c#* }) { store64(alloc(100), 1); alloc_reset(); i = i + 1; }
if (alloc(250000000) == 0) { sys_exit(2); }
sys_exit(poison_sweep());
E
done
room less 400000 "a mapping" "350 MB when 82 MB are closed" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
var i = 0;
while (i < 4000) {
    var b = fl_alloc(20000);
    if (b == 0) { sys_exit(1); }
    fl_free(b);
    i = i + 1;
}
if (fl_alloc(350000000) == 0) { sys_exit(2); }
sys_exit(poison_sweep());
E
room small 14000 "an arena" "6,000 blocks of 3,900 bytes in 14 MB" <<'E'
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
var i = 0;
while (i < 6000) {
    var b = fl_alloc(3900);
    if (b == 0) { sys_exit(1); }
    store64(b, 1);
    fl_free(b);
    i = i + 1;
}
sys_exit(poison_sweep());
E

# ── refused ──────────────────────────────────────────────────────────────────────────────────
# A kernel that refuses, by a length it does not take.
mkdir -p "$T/ref/lib" && cp lib/*.cyr "$T/ref/lib/"
sed 's/syscall(SYS_MMAP, lo, n, 0, 0x4032, 0 - 1, 0)/syscall(SYS_MMAP, lo, 0, 0, 0x4032, 0 - 1, 0)/' lib/poison.cyr > "$T/ref/lib/poison.cyr"
cat > "$T/refused.cyr" <<'E'
#define CYRIUS_POISON
include "lib/syscalls.cyr"
include "lib/freelist.cyr"
poison_trap_set(0);
var a = alloc(16);
alloc(16);
alloc_reset();
var n = alloc(16);
if (a == n || load8(a) != poison_fill()) { sys_exit(1); }
if (poison_sweep() != 0) { sys_exit(2); }
store64(a, 99);
if (poison_sweep() != 1) { sys_exit(3); }
if (poison_violations() != 1) { sys_exit(4); }
var i = 0;
while (i < 3) { alloc(16); alloc_reset(); i = i + 1; }
var p = fl_alloc(100);
fl_free(p);
i = 0;
while (i < 70) { fl_free(fl_alloc(1000000)); i = i + 1; }
if (fl_alloc(100) == p) { sys_exit(5); }
sys_exit(0);
E
if cmp -s lib/poison.cyr "$T/ref/lib/poison.cyr"; then bad "refused: the close is not where this row looks for it in lib/poison.cyr"
else
    make main "$T/ref" "$T/refused.cyr" "$T/refused" && go main "$T/refused" || RC=none
    if [ "$RC" = 0 ] && [ "$(grep -c '^poison: the kernel refused to close pages of the heap ([0-9]* bytes): filled instead$' "$T/refused.out")" = 1 ]; then
        ok "refused: one line, a sweep finds a write into the heap that was filled instead, and a small freed block waits behind 70 MB of large ones"
    else bad "refused: a sweep or the line is missing where the kernel refuses to close: exit $RC (1 not filled, 2 a false report, 3 and 4 the write unseen, 5 a small freed block came back early): $(head -2 "$T/refused.out")"; fi
fi

# ── fuzz ─────────────────────────────────────────────────────────────────────────────────────
"$CC" < cbt/cyrius.cyr > "$T/cyrius" 2> "$T/cli.err" && [ -s "$T/cyrius" ] || bad "fuzz: cbt/cyrius.cyr did not build"
chmod +x "$T/cyrius"; cp "$CC" "$T/cycc"; mkdir -p "$T/p"; ln -s "$ROOT/lib" "$T/p/lib"
cp "$T/keeps.cyr" "$T/p/keeps.fcyr"
printf 'include "lib/syscalls.cyr"\nsys_exit(3);\n' > "$T/p/exits.fcyr"
fz() { ( cd "$T/p" && CYRIUS_RESOLVED=1 "$T/cyrius" fuzz "$@" ) > "$T/fz.out" 2>&1 || true; }
HINT='    likely a closed address: memory used after alloc_reset(), or after fl_free of a block past 4,096 bytes'
fz --poison keeps.fcyr
if grep -qE '^  keeps\.fcyr +FAIL \(killed by signal 11 SIGSEGV\)$' "$T/fz.out" && grep -qxF "$HINT" "$T/fz.out" \
    && grep -q '^  what alloc_reset() took back, .* is closed: ' "$T/fz.out"; then ok "fuzz: --poison names the signal and the likely cause, and its banner says closed"
else bad "fuzz: --poison: the signal, the cause or the banner's line is missing: $(grep -a 'keeps\|likely\|took back' "$T/fz.out" | tr '\n' '|' | cut -c1-400)"; fi
fz --poison=ab keeps.fcyr
if grep -qE '^  keeps\.fcyr +FAIL \(A killed by signal 11 SIGSEGV, B killed by signal 11 SIGSEGV\)$' "$T/fz.out" \
    && [ "$(grep -cxF "$HINT" "$T/fz.out")" = 1 ]; then ok "fuzz: --poison=ab names both legs' signals"
else bad "fuzz: --poison=ab: $(grep -a 'keeps\|likely' "$T/fz.out" | tr '\n' '|' | cut -c1-400)"; fi
fz --poison exits.fcyr
if grep -qE '^  exits\.fcyr +FAIL$' "$T/fz.out" && ! grep -q 'likely' "$T/fz.out"; then ok "fuzz: a harness that only exits is FAIL, with no guess"
else bad "fuzz: a harness that exits 3: $(grep -a 'exits\|likely' "$T/fz.out" | tr '\n' '|' | cut -c1-300)"; fi

if drv_runs main_win; then
    fz --poison --win keeps.fcyr
    if grep -q '^  what alloc_reset() or fl_free took back is filled and not issued again: ' "$T/fz.out" && ! grep -q 'is closed\|likely' "$T/fz.out" \
        && grep -q '^FAIL$' "$T/fz.out" && grep -q '\[after-free\]' "$T/fz.out"; then ok "fuzz: --win: the banner says filled, which is what a Windows harness does on any host"
    else bad "fuzz: --win: the banner or the verdict of a Windows harness is wrong: $(grep -a 'keeps\|likely\|took back\|FAIL' "$T/fz.out" | tr '\n' '|' | cut -c1-400)"; fi
else NOTRUN="$NOTRUN; not run: fuzz --win ($DRV_WHY)"; fi

if [ "$GATE_FAILS" = 0 ]; then echo "PASS: $G ($GATE_ROWS rows$NOTRUN)"; exit 0; fi
echo "FAIL: $G: $GATE_FAILS failed$NOTRUN"
exit 1
