#!/bin/sh
# jmp_to_next.sh — 6.7.20: no `jmp` to the next byte at a fn's entry or after its last `return` (x86).
#
# WHY. Every fn and block closure opened its body with a `jmp` to the defer-flag zeroing trampoline, resolved to its
# own end when the body registered no defer, and every fn ending in `return x;` jumped to the return landing placed
# right after that jmp: `e9 00 00 00 00`, run on every call, 10,121 of them in 6.7.19's cycc. The entry jmp is now
# emitted only for a body whose lexical scan finds `defer` / `secret var` (`_defer_init_jmp`, parse/state.cyr), and
# the last return jmp that ends at the landing is taken back while nothing else already lands there (`_rp_retract`):
# a forward branch patched to that offset before the landing was placed (the `if` round a final `return`) keeps it,
# or the branch would land inside the epilogue.
#
# ROWS. All built by the compiler from src/ (GNU or LLVM objdump reads them: FAIL by name without one).
#   (1) entry: fns, a block closure, an expression closure and a generic instance, none with a defer and none ending
#       in a `return`: exit 0 and no `jmp +0`.
#   (2) returns: fns ending in a `return` — after an `if`, nested, after a loop, a guard then the last, two in a row,
#       in a block closure and a generic instance: exit 0 and no `jmp +0`. Then the kept shape: a branch already
#       landing past the final return keeps its jmp — exactly one `jmp +0`, and the program exits 15. (6.8.7: in a fn that
#       holds `asm`. Off its end any other hands back 0, so code stands between the final return and the landing.)
#   (3) the crossos rows (defer_init_jmp_shapes, return_jmp_to_next_shapes), default, CYRIUS_DCE=1 and CYRIUS_IR=3:
#       every assertion passes. An f64 row there dies if a retracted jmp's jump-source entry is left for the
#       frame-trim's compactor; CYRIUS_DCE=1 compacts with the whole-program registry; under CYRIUS_IR=3 the jmp's
#       node goes too, and the f64 return box at the landing is recorded (LASE deleted it with the last reload).
#   (4) the compiler's own build: CYRIUS_DCE=1 compiles src/ (a registry entry left for a retracted jmp corrupts
#       hundreds of bodies and the self-audit refuses); its `jmp +0` count stays at or under JMP0_CEIL — what is
#       left are the in-loop tail-call selectors (`_tcp_resolve`'s keep verdict, parse/fn/ret.cyr), a different
#       mechanism; a ratchet: lower it when the count falls — and CYRIUS_IR=1 (analysis only) emits the same bytes.
# Rows (2026-12-12): the 6.7.20 tree -> PASS. Mutations, each in a scratch copy: the entry jmp emitted for every
# body -> (1) RED (16 `jmp +0`), (2) RED (17; the kept shape 3) and (4) RED (5,531); `_rp_retract` off -> (1) RED
# (9, the included lib fns' returns), (2) RED (17; 2) and (4) RED (4,680); both landing guards in `_rp_retract_ok`
# dropped -> (2) RED (the kept shape exits 139) and (3) RED (139); the per-fn jump-source pop dropped -> (3) RED (the
# f64 row, SIGSEGV); the registry pop dropped -> (3) and (4) RED ("dead-code elimination corrupted 528 live function
# bodies"); the f64 box's IR record dropped -> (3) RED under CYRIUS_IR=3 (29 of 30); no retraction under CYRIUS_IR ->
# (4) RED (the CYRIUS_IR=1 build differs).
# CHANGELOG [6.7.20]
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || { echo "FAIL: jmp_to_next: cannot cd to $R"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: jmp_to_next: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
OD=""
for o in objdump llvm-objdump; do command -v "$o" > /dev/null 2>&1 && { OD=$o; break; }; done
[ -n "$OD" ] || { echo "FAIL: jmp_to_next: neither objdump nor llvm-objdump is installed - the jmps cannot be counted"; exit 1; }
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: jmp_to_next: no compiler at $CC"; exit 1; }
"$CC" < src/main.cyr > "$T/cc" 2> "$T/cc.err" && [ -s "$T/cc" ] \
    || { echo "FAIL: jmp_to_next: the compiler does not build from src/"; sed -n 1,3p "$T/cc.err"; exit 1; }
chmod +x "$T/cc"
JMP0_CEIL=71   # 6.7.20: every one an in-loop tail-call selector (64 on the x86cg lane; the integration adds
               # cbt's `_ugc_bare`, `return _ugc_block(S, k);` inside its walk — the same shape). 6.8.0: +2, the
               # float class's EFREG_PATCH (x86/float.cyr), `return _fr_patch_lost();` twice inside its walk;
               # +1, a34's `_sfv_org` (decl/struct_copy.cyr), `return _sfv_hd(..);` inside its field walk.
               # 6.8.1: +3, the generic stub's check (parse/fn/stub_copy.cyr): `_gk_inf` returns `_gk_atoks(..)` twice
               # and `_gk_venum` `GENUMNM(..)` once, each inside its walk
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }
# jmp0 <binary>: the number of `e9 00 00 00 00` instructions
jmp0() { "$OD" -d "$1" 2> /dev/null | grep -c 'e9 00 00 00 00 ' || true; }
# build <name> <source> [env...]: compile with the src/-built compiler; 1 when it produced a non-empty binary
build() {
    n=$1; s=$2; shift 2
    if env "$@" "$T/cc" < "$s" > "$T/$n" 2> "$T/$n.err" && [ -s "$T/$n" ]; then chmod +x "$T/$n"; return 0; fi
    bad "$n: does not compile: $(grep -m1 '^error' "$T/$n.err")"
    return 1
}
# runrc <name>: the binary's exit code
runrc() { rc=0; (cd "$T" && timeout 60 "./$1" > "$T/$1.out" 2>&1) || rc=$?; echo "$rc"; }

# ── row 1: no entry jmp without a defer ──────────────────────────────────────────────────────────
cat > "$T/entry.cyr" <<'EOF'
include "lib/fnptr.cyr"
var g = 0;
fn put(x) { g = g + x; }
fn put2(a, b) { g = g + a * b; }
fn gput<T>(x: T) { g = g + x; }
fn with_closures(x) {
    var f = |y| { g = g + y; };
    var h = |y| y + 1;
    fncall1(f, x);
    g = g + fncall1(h, x);
}
put(1);
put2(2, 3);
gput(4);
gput<i32>(5);
with_closures(6);
syscall(60, g - 29);
EOF
if build entry "$T/entry.cyr"; then
    rc=$(runrc entry); n=$(jmp0 "$T/entry")
    if [ "$rc" = 0 ] && [ "$n" = 0 ]; then ok "(1) no defer, no return: exit 0, no jmp +0"
    else bad "(1) no defer, no return: exit $rc (want 0), $n jmp +0 (want 0)"; fi
fi

# ── row 2: no return jmp to the next byte, unless something already lands there ────────────────
cat > "$T/ret.cyr" <<'EOF'
include "lib/fnptr.cyr"
fn after_if(c): i64 { if (c == 1) { return 3; } return 4; }
fn nested(c): i64 {
    if (c > 0) {
        if (c > 5) { return 2; }
        return 1;
    }
    return 0;
}
fn after_loop(n): i64 { var s = 0; while (n > 0) { s = s + n; n = n - 1; } return s; }
fn two(c): i64 { return c + 1; return c + 2; }
fn gid<T>(x: T): T { return x; }
fn closure_last(c): i64 {
    var f = |x| { if (x > 1) { return 1; } return 2; };
    return fncall1(f, c);
}
var t = after_if(1) + after_if(2) + nested(9) + nested(3) + nested(0) + after_loop(4) + two(1) + gid(5) + gid<i32>(6) + closure_last(5);
syscall(60, t - 34);
EOF
if build ret "$T/ret.cyr"; then
    rc=$(runrc ret); n=$(jmp0 "$T/ret")
    if [ "$rc" = 0 ] && [ "$n" = 0 ]; then ok "(2) fns ending in a return: exit 0, no jmp +0"
    else bad "(2) fns ending in a return: exit $rc (want 0), $n jmp +0 (want 0)"; fi
fi
cat > "$T/kept.cyr" <<'EOF'
fn f(c): i64 { asm { 0x90; } if (c == 1) { return 7; } if (c == 2) { return 8; } }
fn main(): i64 { var a = f(1); var b = f(2); f(0); return a + b; }
var x = main();
syscall(60, x);
EOF
if build kept "$T/kept.cyr"; then
    rc=$(runrc kept); n=$(jmp0 "$T/kept")
    if [ "$rc" = 15 ] && [ "$n" = 1 ]; then ok "(2) a branch landing past the final return keeps its jmp: exit 15, one jmp +0"
    else bad "(2) a branch landing past the final return: exit $rc (want 15), $n jmp +0 (want 1)"; fi
fi

# ── row 3: the crossos rows, default and CYRIUS_DCE=1 ────────────────────────────────────────────
for row in defer_init_jmp_shapes return_jmp_to_next_shapes; do
    src=tests/tcyr/crossos/$row.tcyr
    [ -f "$src" ] || { bad "(3) $src is missing"; continue; }
    want=$(grep -cE '^[[:space:]]*assert_eq\(' "$src")
    for mode in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_IR=3; do
        n=$row$(echo "$mode" | tr -d '_=')
        if build "$n" "$src" "$mode"; then
            rc=$(runrc "$n")
            if [ "$rc" = 0 ] && tail -1 "$T/$n.out" | grep -q "^$want passed, 0 failed"; then ok "(3) $row $mode: $want passed"
            else bad "(3) $row $mode: exit $rc, want '$want passed, 0 failed', got: $(tail -1 "$T/$n.out")"; fi
        fi
    done
done

# ── row 4: the compiler's own build ──────────────────────────────────────────────────────────────
if CYRIUS_DCE=1 "$T/cc" < src/main.cyr > "$T/ccd" 2> "$T/ccd.err" && [ -s "$T/ccd" ]; then ok "(4) CYRIUS_DCE=1 compiles src/"
else bad "(4) CYRIUS_DCE=1 does not compile src/: $(grep -m1 '^error' "$T/ccd.err")"; fi
# The census reads the compiler the src/-built one builds: its own codegen, not build/cycc's.
if "$T/cc" < src/main.cyr > "$T/cc2" 2> "$T/cc2.err" && [ -s "$T/cc2" ]; then
    n=$(jmp0 "$T/cc2")
    if [ "$n" -le "$JMP0_CEIL" ]; then ok "(4) the compiler holds $n jmp +0 (ceiling $JMP0_CEIL)"
    else bad "(4) the compiler holds $n jmp +0, over the ceiling $JMP0_CEIL"; fi
    # CYRIUS_IR=1 is analysis only: it must emit what the default build does, jmps taken back included.
    if CYRIUS_IR=1 "$T/cc" < src/main.cyr > "$T/cci" 2> /dev/null && cmp -s "$T/cci" "$T/cc2"; then ok "(4) CYRIUS_IR=1 builds the default build's bytes"
    else bad "(4) the CYRIUS_IR=1 build of src/ differs from the default build"; fi
else
    bad "(4) the src/-built compiler does not build src/: $(grep -m1 '^error' "$T/cc2.err")"
fi

if [ "$fails" = 0 ]; then echo "PASS: jmp_to_next — no jmp to the next byte at a fn's entry or after its last return"; exit 0; fi
echo "FAIL: jmp_to_next — $fails check(s) failed"
exit 1
