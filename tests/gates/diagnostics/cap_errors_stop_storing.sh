#!/bin/sh
# 6.6.10: every compiler table cap that REPORTS must also STOP STORING.
#
# v6.4.62 (multi-error) turned ERR_MSG from exit into print-and-return. Caps written
# before that relied on ERR_MSG not coming back, so they silently became
# report-then-store: the error was printed and the write it guarded still ran, past
# the end of a fixed heap-map region. One root cause, six sites, one gate:
#   await      _coro_rcp[] past _CORO_MAX_SUSP        -> compiler SIGSEGV (rc 139)
#   continue   S+0x18F8A0 patch slots, 9th onward      -> swept ~16 KB of heap-map state
#                                                         (use_count at 0x1903D0 -> rc 139)
#              6.6.20: the array is gone (a growable vector, `_cont_vec`) and so is the cap,
#              which counted the whole loop NEST and blamed the inner loop; that row now
#              asserts 400 continues compile, bind and leave later diagnostics intact.
#   REGSTRUCT  struct 1025+ written over fcount[0]    -> struct 0's size corrupted (2,047 and 32,768 entries since
#                                                         6.8.9); and
#                                                         DUMP_STRUCTS ran per refused struct
#                                                         (80,753 stderr lines at 1100)
#   ADDFIELD   field 257+ stored anyway               -> sizeof grew past the cap
#   ADDFIELD   pool entry 8192+ written over the name pool
#   PP_DEFINE  17th hash landed on value[0]; the count grew, so the flag was DEFINED
#   PP_PREDEFINE the same cap (builtin-only callers: a source-premise row)
# Each behavioural row FAILS on the pre-6.6.10 compiler. CHANGELOG [6.6.10]
#
# mutant: await_stores_on src/frontend/parse/expr/factor.cyr - "in one `async fn` (max 63)\", 58);\n            return 0;" => "in one `async fn` (max 63)\", 58);" -> "await x86: rc"
# mutant: struct_stores_on src/frontend/parse/types/struct.cyr REGSTRUCT "ERR_MSG(S, \"too many struct definitions (max 2047)\", 38);\n        return 0;" => "ERR_MSG(S, \"too many struct definitions (max 2047)\", 38);" -> "structs: the first refused struct was stored"
# mutant: field_stores_on src/frontend/parse/types/struct.cyr ADDFIELD "(max 256)\", 32); return 0; }" => "(max 256)\", 32); }" -> "fields: fields 257+ were stored"
# mutant: pool_stores_on src/frontend/parse/types/struct.cyr ADDFIELD "(32768 max)\", 39); return 0; }" => "(32768 max)\", 39); }" -> "pool: entries past 32768 were stored"
# mutant: union_flag_read_raw src/frontend/parse/types/struct.cyr ADDFIELD "var fc = raw & 0x7FFFFFFFFFFFFFFF;" => "var fc = raw;" -> "union fields: rc 0"
# mutant: define_stores_on src/frontend/lex/pp/macro.cyr PP_DEFINE "(max 16)\"); return 0; }" => "(max 16)\"); }" -> "pp define: #define past the cap was stored"
# mutant: predefine_stores_on src/frontend/lex/pp/macro.cyr PP_PREDEFINE "return 0; }" => "}" -> "pp predefine: the cap in PP_PREDEFINE"
#
# The cx await row cannot reach the cap: cx refuses a mid-body `await` BY NAME before the
# suspend table fills, and the row asks for that refusal. x86_64, aarch64 and riscv64 (the last two
# since 6.8.4, when they got a coroutine frame) ask for the cap. Never a bare rc 1, which any unrelated
# error would satisfy.
#
# Exit 77 (SKIP, 6.6.11) only when the gate cannot run at all (no compiler, no temp dir).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: cap_errors_stop_storing: no compiler at $CC"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: cap_errors_stop_storing: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 77; }
trap 'rm -rf "$D"' EXIT
cd "$ROOT"

fail=0
bad() { echo "FAIL: cap_errors_stop_storing: $*"; fail=1; }

# compile COMPILER FIXTURE -> sets rc, stderr in $D/err
comp() {
    rc=0
    CYRIUS_ASYNC=1 timeout 120 "$1" < "$2" > "$D/out" 2> "$D/err" || rc=$?
}

# Cross compilers built FROM SOURCE with $CC, so a source revert flips the rows red
# rather than being masked by a stale build/cycc_* binary.
"$CC" < src/main_aarch64.cyr > "$D/cc_aa" 2>/dev/null && chmod +x "$D/cc_aa" || bad "aarch64 cross-compiler build failed"
"$CC" < src/main_riscv64.cyr > "$D/cc_rv" 2>/dev/null && chmod +x "$D/cc_rv" || bad "riscv64 cross-compiler build failed"
"$CC" < src/main_cx.cyr > "$D/cc_cx" 2>/dev/null && chmod +x "$D/cc_cx" || bad "cx cross-compiler build failed"

# ── await: 600 suspend points in one coroutine (cap 63) ─────────────────────────────
{
    printf 'include "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/fmt.cyr"\n'
    printf 'include "lib/vec.cyr"\ninclude "lib/syscalls.cyr"\ninclude "lib/async.cyr"\n'
    echo 'fn nopark(): i64 { return 0; }'
    echo 'async fn steps(C): i64 {'
    echo '    var x = 0;'
    awk 'BEGIN { for (i = 0; i < 600; i++) printf "    var s%d = await nopark();\n", i }'
    echo '    return x;'
    echo '}'
    echo 'fn main(): i64 { alloc_init(); var C = steps(0); var r = future_force(C); return 0; }'
    echo 'var e = main();'
    echo 'syscall(60, e);'
} > "$D/aw.cyr"
comp "$CC" "$D/aw.cyr"
[ "$rc" = 1 ] || bad "await x86: rc $rc, want 1 (139 = the _coro_rcp overflow)"
grep -q 'too many `await` suspend points' "$D/err" || bad "await x86: cap message missing"
for w in aa rv; do
    [ -x "$D/cc_$w" ] || continue
    comp "$D/cc_$w" "$D/aw.cyr"
    [ "$rc" = 1 ] || bad "await cc_$w: rc $rc, want 1 (139 = the _coro_rcp overflow)"
    grep -q 'too many `await` suspend points' "$D/err" || bad "await cc_$w: cap message missing"
done
if [ -x "$D/cc_cx" ]; then
    comp "$D/cc_cx" "$D/aw.cyr"
    [ "$rc" = 1 ] || bad "await cx: rc $rc, want 1"
    grep -q 'mid-body suspend is not supported here (the cx backend' "$D/err" || bad "await cx: the refusal does not name cx"
fi

# ── continue: no cap since 6.6.20 (RPF-05) ─────────────────────────────────────────────
# 400 in one for-loop, then a real error in a later fn: the ONLY error is the later one
# (the pending jumps are a growable vector now, so there is nothing to sweep and no cap).
{
    echo 'var gg = 3;'
    echo 'fn main(): i64 { var s = 0; for (var i = 0; i < 3; i = i + 1) {'
    awk 'BEGIN { for (i = 0; i < 400; i++) printf "  if (i == %d) { continue; }\n", i }'
    echo '  var k = 5; s = s + k;'
    echo '} return s; }'
    echo 'fn h(): i64 { var t = 9; return t + gg + cap_marker_after_continues; }'
    echo 'var e = main(); syscall(60, e);'
} > "$D/ct.cyr"
comp "$CC" "$D/ct.cyr"
[ "$rc" = 1 ] || bad "continue: rc $rc, want 1 (the later fn's error)"
grep -q 'too many continue statements' "$D/err" && bad "continue: the retired 8-continue cap fired"
grep -q "cap_marker_after_continues" "$D/err" || bad "continue: the later error was not reported (state corrupted?)"
# ... and they RUN: 400 continues skip i = 0..399 of 410 trips, so 10 reach the add.
{
    echo 'fn main(): i64 { var s = 0; for (var i = 0; i < 410; i = i + 1) {'
    awk 'BEGIN { for (i = 0; i < 400; i++) printf "  if (i == %d) { continue; }\n", i }'
    echo '  s = s + 1;'
    echo '} return s; }'
    echo 'var e = main(); syscall(60, e);'
} > "$D/cr.cyr"
comp "$CC" "$D/cr.cyr"
if [ "$rc" = 0 ]; then
    chmod +x "$D/out"; got=0; timeout 20 "$D/out" || got=$?
    [ "$got" = 10 ] || bad "continue: 400 continues ran to $got, want 10"
else
    bad "continue: 400 continues in one loop refused (rc $rc): $(grep -m1 '^error' "$D/err")"
fi
# The nest is not one budget (RPF-05): 5 continues in the outer for and 4 in the inner one were
# refused "max 8" on the INNER loop's 4th, though neither loop had more than 5.
{
    echo 'fn main(): i64 { var n = 0; for (var i = 0; i < 10; i = i + 1) {'
    awk 'BEGIN { for (i = 1; i <= 5; i++) printf "  if (i == %d) { continue; }\n", i }'
    echo '  for (var j = 0; j < 10; j = j + 1) {'
    awk 'BEGIN { for (i = 1; i <= 4; i++) printf "    if (j == %d) { continue; }\n", i }'
    echo '    n = n + 1;'
    echo '  } } return n; }'
    echo 'var e = main(); syscall(60, e);'
} > "$D/cn.cyr"
comp "$CC" "$D/cn.cyr"
if [ "$rc" = 0 ]; then
    chmod +x "$D/out"; got=0; timeout 20 "$D/out" || got=$?
    [ "$got" = 30 ] || bad "continue nest: ran to $got, want 30 (5 outer trips x 6 inner)"
else
    bad "continue nest: 5 outer + 4 inner refused (rc $rc): $(grep -m1 '^error' "$D/err")"
fi

# ── REGSTRUCT: 2123 structs (cap 2047), then a union and a struct past the cap ─────
# The two callers must skip a refused body: indexing it with sid - 1 = -1 writes the union
# flag over struct 2046's name slot and reads a garbage field count for the struct.
{
    awk 'BEGIN { for (i = 0; i < 2123; i++) printf "struct S%d { a; }\n", i }'
    echo 'union UPast { a; b; }'
    echo 'struct SPast { a; b; }'
    echo '#assert sizeof(S0) == 8;'
    echo '#assert sizeof(S2046) == 8;'
    echo 'fn past(): i64 { var t: S2047; return t.a; }'
    echo 'syscall(60, 0);'
} > "$D/st.cyr"
comp "$CC" "$D/st.cyr"
[ "$rc" = 1 ] || bad "structs: rc $rc, want 1"
grep -q 'too many struct definitions' "$D/err" || bad "structs: cap message missing"
grep -q '#assert failed' "$D/err" && bad "structs: a refused struct was stored (over struct 0's field count, or at index -1 over struct 2046's name)"
# 6.8.9: the tables have room for 4,096, so what the first refused one left there hurt nobody yet: its name must be unknown
grep -q "unknown type 'S2047'" "$D/err" || bad "structs: the first refused struct was stored"
grep -q "unknown type 'S2046'" "$D/err" && bad "structs: a refused union/struct body wrote at index -1 (struct 2046's name slot)"
n=$(grep -c 'structs registered' "$D/err")
[ "$n" = 1 ] || bad "structs: DUMP_STRUCTS ran $n times, want once"
lines=$(wc -l < "$D/err")
[ "$lines" -le 2223 ] || bad "structs: $lines stderr lines, want <= 2223 (the dump is once, not per refused struct)"
# 6.7.16: the refusal itself once too — each refused declaration ends at its own `}` (pass 1's `_tl_decl1`), and every
# struct past the cap printed it again (78 lines; measured RED at 6b80792df..9af62f08a, 1259 stderr lines).
n=$(grep -c 'too many struct definitions' "$D/err")
[ "$n" = 1 ] || bad "structs: the cap refusal printed $n times, want once"

# ── ADDFIELD: 300 fields in one struct (cap 256) ───────────────────────────────────
{
    echo 'struct Big {'
    awk 'BEGIN { for (i = 0; i < 300; i++) printf "  f%d;\n", i }'
    echo '}'
    echo 'struct After { x; y; }'
    echo '#assert sizeof(Big) == 2048;'
    echo '#assert sizeof(After) == 16;'
    echo 'fn last(): i64 { var b: Big; return b.f299; }'
    echo 'syscall(60, 0);'
} > "$D/fl.cyr"
comp "$CC" "$D/fl.cyr"
[ "$rc" = 1 ] || bad "fields: rc $rc, want 1"
grep -q 'too many struct fields' "$D/err" || bad "fields: cap message missing"
# 6.7.23: an `#assert` on a struct the parser refused a field of says nothing, so the field itself is asked for
grep -q "unknown field 'f299' on struct 'Big'" "$D/err" || bad "fields: fields 257+ were stored (b.f299 reads)"
grep -q '#assert failed' "$D/err" && bad "fields: the next struct's layout moved (sizeof(After) != 16)"

# ── ADDFIELD pool: 140 x 250 = 35000 entries (pool 32768), then one more struct ─────
{
    awk 'BEGIN { for (s = 0; s < 140; s++) { printf "struct T%d {\n", s; for (i = 0; i < 250; i++) printf "  f%d;\n", i; print "}" } }'
    echo 'struct TPast { a; b; }'
    echo 'fn past(): i64 { var t: TPast; return t.b; }'
    echo 'fn first(): i64 { var t: T0; return t.f249; }'
    echo 'syscall(60, 0);'
} > "$D/pool.cyr"
comp "$CC" "$D/pool.cyr"
[ "$rc" = 1 ] || bad "pool: rc $rc, want 1"
grep -q 'struct field pool exhausted' "$D/err" || bad "pool: cap message missing"
grep -q "unknown field 'b' on struct 'TPast'" "$D/err" || bad "pool: entries past 32768 were stored (t.b reads)"
grep -q "unknown field 'f249' on struct 'T0'" "$D/err" && bad "pool: entries past 32768 were stored (over the field-name pool: T0 lost f249)"

# ── union flag: a union keeps bit 63 in its field count (6.6.11) ────────────────────
# Read raw, that count was negative, so a union's 256 cap never fired, and the flag rode the
# pool top into every later struct, so the pool's cap never fired for anything after a
# union — the writes ran on past the pool and corrupted the compiler's own tables (the pool
# row below reported "passing integer literal 8 to 'alloc'" from lib/). CHANGELOG [6.6.11]
{
    echo 'union UBig {'
    awk 'BEGIN { for (i = 0; i < 300; i++) printf "  f%d;\n", i }'
    echo '}'
    echo 'syscall(60, 0);'
} > "$D/ufl.cyr"
comp "$CC" "$D/ufl.cyr"
[ "$rc" = 1 ] || bad "union fields: rc $rc, want 1 (0 = the 256 cap never fires on a union)"
grep -q 'too many struct fields' "$D/err" || bad "union fields: cap message missing"
{
    echo 'include "lib/syscalls.cyr"'
    echo 'union U0 { a; b; }'
    awk 'BEGIN { for (s = 0; s < 140; s++) { printf "struct T%d {\n", s; for (i = 0; i < 250; i++) printf "  f%d;\n", i; print "}" } }'
    echo 'struct TPast { a; b; }'
    echo 'fn past(): i64 { var t: TPast; return t.b; }'
    echo 'syscall(60, 0);'
} > "$D/upool.cyr"
comp "$CC" "$D/upool.cyr"
[ "$rc" = 1 ] || bad "union-first pool: rc $rc, want 1"
grep -q 'struct field pool exhausted' "$D/err" || bad "union-first pool: cap message missing (the union flag disabled the pool's cap)"
grep -q "unknown field 'b' on struct 'TPast'" "$D/err" || bad "union-first pool: entries past 32768 were stored"
{
    echo 'union UA { a; b: i64; }'
    echo 'struct SB { x; y; z; }'
    echo 'union UC { p; q; r; s; }'
    echo '#assert sizeof(UA) == 8;'
    echo '#assert sizeof(SB) == 24;'
    echo '#assert sizeof(UC) == 8;'
    echo 'syscall(60, 0);'
} > "$D/ulay.cyr"
comp "$CC" "$D/ulay.cyr"
[ "$rc" = 0 ] || { bad "union layout: rc $rc, want 0 (a masked count must keep the union flag)"; head -3 "$D/err"; }

# ── PP_DEFINE: 20 user #defines (table of 16 incl. builtins) ──────────────────────
{
    awk 'BEGIN { for (i = 0; i < 20; i++) printf "#define D%d %d\n", i, i }'
    echo 'var a = 1;'
    echo 'var b = 2;'
    echo '#ifdef D19'
    echo 'var c = pp_marker_past_the_cap;'
    echo '#endif'
    echo 'syscall(60, 0);'
} > "$D/pp.cyr"
comp "$CC" "$D/pp.cyr"
[ "$rc" = 1 ] || bad "pp define: rc $rc, want 1"
grep -q 'too many preprocessor #define/flag entries' "$D/err" || bad "pp define: cap message missing"
grep -q 'pp_marker_past_the_cap' "$D/err" && bad "pp define: #define past the cap was stored (D19 is defined)"

# ── PP_PREDEFINE: only builtin callers (no user input reaches it) — source premise ──
awk '/^fn PP_PREDEFINE\(/ { f = 1 } f && /_pp_flag_count >= 16/ { print; exit }' src/frontend/lex/pp/macro.cyr | grep -q 'return 0;' \
    || bad "pp predefine: the cap in PP_PREDEFINE does not return after ERR_MSG"
awk '/^fn PP_DEFINE\(/ { f = 1 } f && /_pp_flag_count >= 16/ { print; exit }' src/frontend/lex/pp/macro.cyr | grep -q 'return 0;' \
    || bad "pp define: the cap in PP_DEFINE does not return after ERR_MSG"

[ "$fail" = 0 ] || exit 1
echo "PASS: every report-then-store cap stops storing (await x86 + aarch64/cx named refusal, continue uncapped since 6.6.20, REGSTRUCT, ADDFIELD, pool, union count + union-first pool, PP_DEFINE/PREDEFINE; 6.6.10/6.6.11)"
