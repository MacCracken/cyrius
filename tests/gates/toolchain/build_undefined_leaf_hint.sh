#!/bin/sh
# Gate: a build that fails on undefined names says WHICH stdlib leaf defines each one and how to
# fix the manifest (6.6.18, the D4 consumer-impact review).
#
# ⛔ WHY. After P4 option 2 a sidecar names only what its bundle needs, so a consumer that relied
# on a producer's OVER-reported sidecar loses a leaf it never declared. takumi declares stdlib
# `sandhi`; lib/sandhi.cyr includes nothing and needs `sakshi`, which only sigil's old sidecar
# vendored. Its build then printed `undefined function 'sakshi_span_enter' ... refusing to emit
# binary with 2 reachable undefined function(s)` — the symbols, not the cause, not the remedy.
# compile() now captures the compiler's stderr (when no caller does), relays it whole, and for
# a failed compile looks every undefined name up in the stdlib snapshot index (distlib's: family
# directories, the dispatcher rule, folds only when nothing else declares the name).
#
# Axes
#   1  a consumer calling clock_now_ns() with only `string` declared FAILS, the compiler's own
#      `undefined function 'clock_now_ns'` is still printed, and a `hint:` names leaf `chrono`
#      and `[deps] stdlib` (old: no hint)
#   2  a peer's symbol is credited to its DISPATCHER: SYS_MMAP -> `syscalls`, never a per-arch peer
#   3  no false advice: a name no stdlib leaf defines gets no hint
#   4  anti-vacuous: with `chrono` declared the same build succeeds and prints no hint
#   5  the source repo's own lib/ is the one it names (6.7.19)
#   6-10 the remedy follows the compile's stdlib: [test] stdlib for a test / bench unit, an include
#      under [build] test_standalone; a leaf the compile prepends gets none (6.7.20)
#   11 a fn the compiler makes of what a leaf declares has its hint: a method `ZzM_m1` of `impl ZzM`, an
#      accessor `ZzM_x` of a `#derive(accessors)` (6.7.22)
#   12 a plain `cyrius check` names --with-deps, and the option helps; on a leaf [deps] does not hold, an include; for a
#      bare-metal target the second file of one command line is judged as the first (6.8.6)
# mutant: check_untold cbt/commands/check.cyr cmd_check "if (was_skip == 0) { _check_alone = 1; }" => "" -> "axis 12"
# mutant: second_file_prepended cbt/commands/check.cyr cmd_check "_skip_deps = was_skip;" => "_skip_deps = 0;" -> "axis 12: the second file"
# mutant: declared_only cbt/commands/distlib/verify.cyr _cc_hint_owner "_distlib_snap_has(i - 1, nm, nlen)" => "_src_ids_has(vec_get(_dl_snap_sets, i - 1), nm, nlen)" -> "axis 11"
# 6.7.21 (test-suite pass B): the compiler under test failing to build what this gate stages (the CLI,
# cycc_aarch64) is a FAIL — it exited 77, so a broken compiler read as "could not run". CHANGELOG [6.7.21]
set -eu
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: build_undefined_leaf_hint: no compiler at $CC"; exit 77; }
HOMEDIR=${CYRIUS_HOME:-"$HOME/.cyrius"}
VER=$(cat "$ROOT/VERSION")
[ -d "$HOMEDIR/versions/$VER/lib" ] || [ -d "$HOMEDIR/lib" ] || { echo "SKIP: build_undefined_leaf_hint: no stdlib snapshot under $HOMEDIR"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: build_undefined_leaf_hint: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
fail() { echo "FAIL: build_undefined_leaf_hint: $1"; exit 1; }
CLI=${CYRIUS_BIN:-}
mkdir -p "$W/tools"
if [ -z "$CLI" ]; then
    ( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$W/tools/cyrius" 2>/dev/null ) || { echo "FAIL: build_undefined_leaf_hint: cbt/cyrius.cyr did not build — the compiler under test did not build it"; exit 1; }
else
    cp "$CLI" "$W/tools/cyrius"
fi
cp "$CC" "$W/tools/cycc" && chmod +x "$W/tools/cyrius" "$W/tools/cycc"
CLI="$W/tools/cyrius"

mkproj() {  # mkproj <dir> <stdlib list> <main body>
    d="$W/$1"; mkdir -p "$d/src"
    printf '[package]\nname = "hp"\nversion = "0.1.0"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/hp"\n\n[deps]\nstdlib = [%s]\n' "$VER" "$2" > "$d/cyrius.cyml"
    printf '%s\nvar r = main();\nsyscall(60, r);\n' "$3" > "$d/src/main.cyr"
    echo "$d"
}
build() { ( cd "$1" && CYRIUS_HOME="$HOMEDIR" CYRIUS_RESOLVED=1 "$CLI" build 2>&1 ); }

# ── axis 1 ───────────────────────────────────────────────────────────────────────────
A=$(mkproj a '"string"' 'fn main(): i64 { return clock_now_ns() & 1; }')
rc=0; OA=$(build "$A") || rc=$?
[ "$rc" -ne 0 ] || fail "axis 1 premise: the build succeeded without chrono"
echo "$OA" | grep -q "undefined function 'clock_now_ns'" || fail "axis 1: the compiler's own diagnostic was lost: $(echo "$OA" | head -4)"
echo "$OA" | grep -q "^hint: 'clock_now_ns' is defined by stdlib leaf 'chrono' — add it to \[deps\] stdlib in cyrius.cyml$" \
    || fail "axis 1: no hint naming leaf 'chrono' for clock_now_ns: $(echo "$OA" | grep -i 'hint\|undefined' | head -4)"

# ── axis 2 ───────────────────────────────────────────────────────────────────────────
B=$(mkproj b '"string"' 'fn main(): i64 { return SYS_MMAP & 0; }')
rc=0; OB=$(build "$B") || rc=$?
[ "$rc" -ne 0 ] || fail "axis 2 premise: the build succeeded without syscalls"
echo "$OB" | grep -q "^hint: 'SYS_MMAP' is defined by stdlib leaf 'syscalls' " \
    || fail "axis 2: SYS_MMAP was not credited to the dispatcher 'syscalls': $(echo "$OB" | grep -i 'hint\|undefined' | head -3)"

# ── axis 3 ───────────────────────────────────────────────────────────────────────────
C=$(mkproj c '"string"' 'fn main(): i64 { return _hint_no_such_fn_anywhere(); }')
rc=0; OC=$(build "$C") || rc=$?
[ "$rc" -ne 0 ] || fail "axis 3 premise: the build succeeded"
echo "$OC" | grep -q "^hint:" && fail "axis 3: a name no stdlib leaf defines got advice: $(echo "$OC" | grep '^hint:')"

# ── axis 4 ───────────────────────────────────────────────────────────────────────────
D=$(mkproj d '"string", "chrono"' 'fn main(): i64 { return clock_now_ns() & 0; }')
rc=0; OD=$(build "$D") || rc=$?
[ "$rc" -eq 0 ] || fail "axis 4: the build with chrono declared failed (rc $rc): $(echo "$OD" | tail -4)"
echo "$OD" | grep -q "^hint:" && fail "axis 4: a successful build printed a hint"

# axis 5 (6.7.19): in the cyrius SOURCE repo ([package] name = "cyrius") the hint attributes
# against the tree's own lib/ — what that build compiles (./build/cycc and ./lib win there) — not
# the pinned store's snapshot. Mid-release the two differ: the store's named sankoch for the
# ERR_CHECKSUM_MISMATCH the tree's sankoch 2.10.1 had renamed. So a name only the tree's lib/
# defines is credited to its leaf, and a name only the store defines (chrono's clock_now_ns,
# absent from this lib/) gets no advice. RED against the pre-6.7.19 CLI (it named chrono, and
# nothing for the tree's name). CHANGELOG [6.7.19]
E="$W/srcrepo"; mkdir -p "$E/src" "$E/lib"
printf '[package]\nname = "cyrius"\nversion = "0.1.0"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/hp"\n\n[deps]\nstdlib = ["string"]\n' "$VER" > "$E/cyrius.cyml"
cp "$ROOT/lib/string.cyr" "$E/lib/string.cyr"
printf 'fn zz_tree_only_fn(): i64 { return 7; }\n' > "$E/lib/zz_tree_only.cyr"
printf 'fn main(): i64 { return zz_tree_only_fn() + clock_now_ns(); }\nvar r = main();\nsyscall(60, r);\n' > "$E/src/main.cyr"
rc=0; OE=$(build "$E") || rc=$?
[ "$rc" -ne 0 ] || fail "axis 5 premise: the source-repo build succeeded"
echo "$OE" | grep -q "^hint: 'zz_tree_only_fn' is defined by stdlib leaf 'zz_tree_only' " \
    || fail "axis 5: in the source repo the tree's own lib/ leaf was not named: $(echo "$OE" | grep -i 'hint\|undefined' | head -4)"
echo "$OE" | grep -q "^hint: 'clock_now_ns'" && fail "axis 5: in the source repo a name only the pinned store defines got advice: $(echo "$OE" | grep '^hint:')"

# axis 11 (6.7.22)
printf '#derive(accessors)\nstruct ZzM { x; }\nimpl ZzM { fn m1(self): i64 { return 7; } }\n' > "$E/lib/zz_made.cyr"
printf 'fn main(): i64 { return ZzM_m1(0) + ZzM_x(0); }\nvar r = main();\nsyscall(60, r);\n' > "$E/src/main.cyr"
rc=0; OM=$(build "$E") || rc=$?
[ "$rc" -ne 0 ] || fail "axis 11 premise: the build succeeded without zz_made"
for n in ZzM_m1 ZzM_x; do
    echo "$OM" | grep -q "^hint: '$n' is defined by stdlib leaf 'zz_made' " \
        || fail "axis 11: no hint for $n, which the compiler makes of lib/zz_made.cyr: $(echo "$OM" | grep -i 'hint\|undefined' | head -4)"
done

# axes 6-10 (6.7.20): the remedy follows where the failing compile's stdlib came from. A test /
# bench / fuzz unit takes a test-only leaf from [test] stdlib, and a compile that prepends none
# ([build] test_standalone) needs an include; 6.7.19 said "add it to [deps] stdlib" for both. Its
# in-scope check read the [deps] list as what the compile saw: under test_standalone a leaf [deps]
# declares got no hint at all, and in a test unit a leaf [test] stdlib already prepends got "add it".
# Met on a fresh `cyrius port` (its .bcyr, with no bench in [test] stdlib). RED against the 6.7.19
# CLI: axes 6, 7, 8, 9 and 10.
tproj() {  # tproj <dir> <[build] extra line> <[deps] stdlib> <[test] stdlib, or -> <ext> <body>
    d="$W/$1"; mkdir -p "$d/src" "$d/tests"
    printf '[package]\nname = "tp"\nversion = "0.1.0"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\n%s\n\n[deps]\nstdlib = [%s]\n' \
        "$VER" "$2" "$3" > "$d/cyrius.cyml"
    if [ "$4" != - ]; then printf '\n[test]\nstdlib = [%s]\n' "$4" >> "$d/cyrius.cyml"; fi
    printf '%b\n' "$6" > "$d/tests/t.$5"
    echo "$d"
}
verb() { ( cd "$1" && CYRIUS_HOME="$HOMEDIR" CYRIUS_RESOLVED=1 "$CLI" "$2" "tests/t.$3" 2>&1 ); }
TREM="add it to \[test\] stdlib in cyrius.cyml (or to \[deps\] stdlib if the program calls it too)$"
SREM="include it in the file (this compile prepends no stdlib: \[build\] test_standalone, --no-deps or a bare-metal target)$"

T6=$(tproj t6 '' '"string"' - tcyr 'var t = clock_now_ns();\nsyscall(60, 0);')
rc=0; O6=$(verb "$T6" test tcyr) || rc=$?
[ "$rc" -ne 0 ] || fail "axis 6 premise: the test compiled without chrono"
echo "$O6" | grep -q "^hint: 'clock_now_ns' is defined by stdlib leaf 'chrono' — $TREM" \
    || fail "axis 6: a test unit's hint does not name [test] stdlib: $(echo "$O6" | grep '^hint:' | head -2)"

T7=$(tproj t7 '' '"string"' '"assert"' bcyr 'var b = bench_new("n");\nbench_report(b);\nsyscall(60, 0);')
rc=0; O7=$(verb "$T7" bench bcyr) || rc=$?
[ "$rc" -ne 0 ] || fail "axis 7 premise: the bench compiled without the bench leaf"
echo "$O7" | grep -q "^hint: 'bench_new' is defined by stdlib leaf 'bench' — $TREM" \
    || fail "axis 7: a bench unit's hint does not name [test] stdlib: $(echo "$O7" | grep '^hint:' | head -2)"

T8=$(tproj t8 'test_standalone = true' '"string"' - tcyr 'include "lib/syscalls.cyr"\nvar t = clock_now_ns();\nsyscall(60, 0);')
rc=0; O8=$(verb "$T8" test tcyr) || rc=$?
[ "$rc" -ne 0 ] || fail "axis 8 premise: the standalone test compiled without chrono"
echo "$O8" | grep -q "^hint: 'clock_now_ns' is defined by stdlib leaf 'chrono' — $SREM" \
    || fail "axis 8: a standalone test's hint does not say to include the leaf: $(echo "$O8" | grep '^hint:' | head -2)"

T9=$(tproj t9 'test_standalone = true' '"string", "chrono"' - tcyr 'include "lib/syscalls.cyr"\nvar t = clock_now_ns();\nsyscall(60, 0);')
rc=0; O9=$(verb "$T9" test tcyr) || rc=$?
[ "$rc" -ne 0 ] || fail "axis 9 premise: the standalone test compiled (the [deps] leaf is not prepended there)"
echo "$O9" | grep -q "^hint: 'clock_now_ns' is defined by stdlib leaf 'chrono' — $SREM" \
    || fail "axis 9: a standalone test lost the hint for a leaf [deps] declares: $(echo "$O9" | grep -i 'hint\|undefined' | head -3)"

# A name only another target's peer of the dispatcher defines: the leaf IS prepended ([test]
# stdlib), so "add it" would be wrong advice — the in-scope rule axis 4's build relies on.
T10=$(tproj t10 '' '"string"' '"syscalls"' tcyr 'var t = sys_self_exe_w(0, 0);\nsyscall(60, 0);')
rc=0; O10=$(verb "$T10" test tcyr) || rc=$?
[ "$rc" -ne 0 ] || fail "axis 10 premise: sys_self_exe_w resolved on this target"
echo "$O10" | grep -q "undefined function 'sys_self_exe_w'" || fail "axis 10 premise: no undefined sys_self_exe_w: $(echo "$O10" | tail -3)"
echo "$O10" | grep -q "^hint:" && fail "axis 10: a leaf [test] stdlib already prepends got advice: $(echo "$O10" | grep '^hint:')"

# axis 12 (6.8.6): `cyrius check` compiles a file with no stdlib in front of it, unless it has --with-deps. On a new
# project it said "[build] test_standalone, --no-deps or a bare-metal target", and none of them was there.
C12=$(mkproj c12 '"string", "chrono"' 'fn main(): i64 { return clock_now_ns() & 0; }')
chk() { ( cd "$C12" && CYRIUS_HOME="$HOMEDIR" CYRIUS_RESOLVED=1 "$CLI" check "$@" 2>&1 ); }
rc=0; O12=$(chk src/main.cyr) || rc=$?
[ "$rc" -ne 0 ] || fail "axis 12 premise: the file checked clean without chrono"
echo "$O12" | grep -q "^hint: 'clock_now_ns' is defined by stdlib leaf 'chrono' — check it with --with-deps, which prepends \[deps\] stdlib, or include it in the file$" \
    || fail "axis 12: a plain check does not name --with-deps: $(echo "$O12" | grep '^hint:' | head -2)"
rc=0; O12=$(chk --with-deps src/main.cyr) || rc=$?
[ "$rc" -eq 0 ] || fail "axis 12: the option it names does not help (rc $rc): $(echo "$O12" | tail -3)"
printf 'fn main(): i64 { return bench_new("n") & 0; }\nvar r = main();\nsyscall(60, r);\n' > "$C12/src/main.cyr"
O12=$(chk src/main.cyr) || true
echo "$O12" | grep -q "^hint: 'bench_new' is defined by stdlib leaf 'bench' — include it in the file (a check without --with-deps prepends no stdlib)$" \
    || fail "axis 12: a plain check on a leaf [deps] does not hold: $(echo "$O12" | grep '^hint:' | head -2)"
# A bare-metal build puts no stdlib in front of the program. The check forgot that after its first file, so the second
# one was checked behind [deps] stdlib and passed: `ok:` for a file that does not build.
printf 'kernel;\nvar n = 0;\nn = strlen("abc");\n' > "$C12/src/a.cyr"
cp "$C12/src/a.cyr" "$C12/src/b.cyr"
rc=0; O12=$(chk --with-deps --no-redirect --target=x86_64-bare-metal-elf src/a.cyr src/b.cyr) || rc=$?
echo "$O12" | grep -q "^error: src/a.cyr (compiler exit 1)$" || fail "axis 12: a bare-metal check has a stdlib in front of its first file: $(echo "$O12" | head -4)"
echo "$O12" | grep -q "^error: src/b.cyr (compiler exit 1)$" || fail "axis 12: the second file of a bare-metal check is not judged as the first, the same source: $(echo "$O12" | tail -2)"
echo "$O12" | grep -q "^ok: " && fail "axis 12: a bare-metal check says ok of a file that does not build: $(echo "$O12" | grep '^ok: ')"
[ "$rc" -ne 0 ] || fail "axis 12: a bare-metal check of two files that do not build ends with rc 0"
[ "$(echo "$O12" | grep -c "undefined function 'strlen' (reachable call site)")" = 2 ] || fail "axis 12: the bare-metal check of two files fails on something else: $(echo "$O12" | head -4)"

echo "PASS: build_undefined_leaf_hint (a failed build names the stdlib leaf for each undefined name, dispatcher not peer, no advice for unknown names, silent on success; the source repo's own lib/ is the one it names; a test / bench unit names [test] stdlib, a standalone test an include, a plain check --with-deps, and a bare-metal check judges its second file as its first)"
exit 0
