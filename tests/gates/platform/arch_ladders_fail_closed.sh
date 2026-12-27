#!/bin/sh
# arch_ladders_fail_closed.sh — 6.8.1, the folds 6.8.2
#
# NO LADDER OF THE STANDARD LIBRARY LEAVES AN ARCHITECTURE OUT WITHOUT A WORD.
#
# WHY. Through 6.8.0 lib/ knew two architectures, and 63 of its 77 `#ifdef CYRIUS_ARCH_*` ladders gave a third one
# nothing, or x86's arm. All of it compiled, with exit code 0: the allocator's, the freelist's and poison mode's locks
# were empty (two threads were handed one block), atomic_cas answered 0 for ever, a dozen fences were gone,
# atomic_load_acquire was a plain load, every fncallN answered 0 and called nothing, and dynlib_open ran the x86_64
# loader. A port met each as a wrong answer far from its cause. Now a ladder says "not x86" where that is what it means,
# declines everything but x86_64 where the code is x86_64's, or ends in an `#else` whose `#assert 0` names the fn.
#
# THE FOLDS. The folded stdlibs had 38 such ladders of their own through 6.8.1 (sankoch 13, sigil 11, sakshi 10, bayan
# 3, vani 1). sakshi did not build for riscv64, and with it neither did sigil, vani or lib/tls.cyr. The fence between a
# "this table is finished" flag and the table was gone in bayan, sigil and sankoch. 6.8.2's folds have no such ladder.
#
# THE MADE-UP ARCHITECTURE. src/main.cyr with its CYRIUS_ARCH_X86 predefine spelled CYRIUS_ARCH_PLANTED: a compiler that
# emits x86-64, so its programs run here, and that no ladder has heard of.
#
# Rows:
#   census    programs/dev/stdlib_inventory.cyr --gaps over lib/: no ladder a third architecture falls through (nothing
#             for it, x86's arm, or an `#else` with another architecture's machine code), and the reader saw the
#             ladders. A comment alone in the `#else` answers it, for a place where nothing is right. riscv64's arm
#             answers riscv64, not the port after it; an `#elif`'s answers none. A second row counts the folds' ladders
#             too: the inventory leaves out the files docs/ecosystem.md's table names, so it reads a table with none
#   refuses   every `#assert 0` of lib/ that says "<fn> has no arm for this architecture" is in the fn it names, and the
#             made-up architecture's build of its file prints it, exits non-zero and writes no program; the fns that
#             cannot be right without an arm are among them (a plain load is code, and no census can call it wrong).
#             And with cyrius's own arms given and sakshi's not, every fold builds, or stops at sakshi's four refusals,
#             each once, with no other error but the undefined numbers of the table that sakshi refused
#   right     with those arms given to the made-up architecture (and nothing else changed) the library is right on it:
#             nine tests of the locks, the indirect calls, the loaders and TLS run there. Eight failed on 6.8.0's. A
#             tenth counts the fences of the folds' five publish-once tables; it failed for all five on 6.8.1's
#
# MUTATION (programs/dev/mutate.cyr runs these): a fence given to aarch64 alone; a refusal taken out; a plain load in
# place of one; a refusal that names another fn; the loader's decline for aarch64 alone; a lock behind x86's name; an
# indirect call that drops an argument; aarch64's bytes in every other architecture's arm; an `#elif` for an `#else`. In
# the folds: sigil's fence, then sankoch's, for aarch64 alone; sakshi's numbers with no refusal; its clock answering 0;
# a name that no architecture defines, in vani, then in sakshi beside a refusal.
# mutant: fence_arm_alone lib/sync.cyr mutex_unlock "#ifndef CYRIUS_ARCH_X86" => "#ifdef CYRIUS_ARCH_AARCH64" -> "census: lib/sync.cyr"
# mutant: bytes_for_the_rest lib/atomic.cyr atomic_fence "#ifdef CYRIUS_ARCH_AARCH64" => "#ifndef CYRIUS_ARCH_X86" -> "census: lib/atomic.cyr"
# mutant: elif_for_else lib/atomic.cyr atomic_fence "    #else\n    #ifdef CYRIUS_ARCH_AARCH64\n" => "    #elif CYRIUS_ARCH_AARCH64\n    #ifdef CYRIUS_ARCH_AARCH64\n" -> "census: lib/atomic.cyr"
# mutant: refusal_gone lib/atomic.cyr atomic_cas "    #assert 0 == 1, \"atomic_cas has no arm for this architecture\";\n" => "" -> "census: lib/atomic.cyr"
# mutant: plain_load lib/atomic.cyr atomic_load_acquire "#assert 0 == 1, \"atomic_load_acquire has no arm for this architecture\";" => "ret = load64(p);" -> "refuses: atomic_load_acquire"
# mutant: wrong_name lib/thread.cyr _thread_spawn_detached "\"_thread_spawn_detached has" => "\"_thread_spawn has" -> "refuses: lib/thread.cyr"
# mutant: loader_arm_alone lib/dynlib.cyr dynlib_open "#ifndef CYRIUS_ARCH_X86" => "#ifdef CYRIUS_ARCH_AARCH64" -> "census: lib/dynlib.cyr"
# mutant: decline_arm_alone lib/fdlopen.cyr _fdlopen_mmap_elf_v "#ifndef CYRIUS_ARCH_X86" => "#ifdef CYRIUS_ARCH_AARCH64" -> "right: tests/tcyr/crossos/fdlopen_dynlib_decline.tcyr"
# mutant: lock_behind_x86 lib/freelist.cyr _fl_lock_acquire "    while (atomic_cas(&_fl_lock, 0, 1) == 0) {" => "    while (_fl_lock == 0 - 1) {" -> "right: tests/tcyr/crossos/freelist_thread_safe.tcyr"
# mutant: argument_dropped lib/fnptr.cyr fncall8 "return callptr(fp, a, b, c, d, e, f, g, h);" => "return callptr(fp, a, b, c, d, e, f, g, 0);" -> "right: tests/tcyr/crossos/fncall_stack_args.tcyr"
# mutant: sigil_fence_arm_alone lib/sigil.cyr _sigil_once_acquired "#ifndef CYRIUS_ARCH_X86" => "#ifdef CYRIUS_ARCH_AARCH64" -> "census: lib/sigil.cyr"
# mutant: sankoch_fence_arm_alone lib/sankoch.cyr _sankoch_arena_quiet "    #ifndef CYRIUS_ARCH_X86\n    atomic_fence();\n    #endif\n    return 1;" => "    #ifdef CYRIUS_ARCH_AARCH64\n    atomic_fence();\n    #endif\n    return 1;" -> "right: tests/tcyr/crossos/fold_publish_once_fences.tcyr"
# mutant: sakshi_numbers_gone lib/sakshi.cyr - "#assert 0 == 1, \"lib/sakshi.cyr has no arm for this architecture\";\n" => "" -> "census: lib/sakshi.cyr"
# mutant: sakshi_clock_of_zeros lib/sakshi.cyr _sk_now_ticks "#assert 0 == 1, \"_sk_now_ticks has no arm for this architecture\";" => "return 0;" -> "refuses: _sk_now_ticks"
# mutant: fold_name_undefined lib/vani.cyr vani_observability_enable "    # Nothing to refuse. aarch64's" => "    clock = _VO_UNDEFINED;\n    # Nothing to refuse. aarch64's" -> "refuses: lib/vani.cyr"
# mutant: sakshi_name_undefined lib/sakshi.cyr _sk_open "#assert 0 == 1, \"_sk_open has no arm for this architecture\";" => "#assert 0 == 1, \"_sk_open has no arm for this architecture\";\n    return _SK_NOT_DEFINED;" -> "refuses: lib/sakshi.cyr"
# CHANGELOG [6.8.1] [6.8.2]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=arch_ladders_fail_closed
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# ── census ───────────────────────────────────────────────────────────────────────────────────
"$CC" < programs/dev/stdlib_inventory.cyr > "$T/inv" 2> "$T/err" || true
chmod +x "$T/inv"
# _census <checkout> <floor> <what>: one row. A ladder an earlier row named is not named again.
: > "$T/told"
_census() {
    "$T/inv" --gaps --repo "$1" > "$T/gaps" 2> "$T/err" || true
    NL=$(sed -n 's/^stdlib_inventory: \([0-9]*\) ladders a third .*/\1/p' "$T/gaps")
    { grep '^lib/' "$T/gaps" || true; } | { grep -vxF -f "$T/told" || true; } > "$T/fall"
    r0=$GATE_FAILS
    [ "${NL:-0}" -ge "$2" ] || bad "census: the reader saw ${NL:-no} ladders $3, floor $2: $(head -1 "$T/err")"
    while IFS= read -r l; do
        bad "census: $l (give the fn an arm, \`#ifndef CYRIUS_ARCH_X86\`, or an #else that refuses$4)"
    done < "$T/fall"
    cat "$T/fall" >> "$T/told"
    if [ "$GATE_FAILS" = "$r0" ]; then ok "census: $NL ladders $3, none falls through"; fi
}
_census "$ROOT" 70 "of cyrius's own lib/" ""
mkdir -p "$T/folds/docs" && ln -s "$ROOT/lib" "$ROOT/src" "$ROOT/cyrius.cyml" "$T/folds/" \
    || { echo "FAIL: $G: cannot lay out the folds' census"; exit 1; }
{ grep -v '^| `lib/' docs/ecosystem.md; echo '| `lib/none.cyr` | none |'; } > "$T/folds/docs/ecosystem.md"
_census "$T/folds" 120 "with the folds'" "; a fold's is fixed in the fold's own repo"

# ── the made-up architecture ─────────────────────────────────────────────────────────────────
sed 's/PP_PREDEFINE(S, "CYRIUS_ARCH_X86")/PP_PREDEFINE(S, "CYRIUS_ARCH_PLANTED")/' src/main.cyr > "$T/main.cyr"
n=$(grep -c 'PP_PREDEFINE(S, "CYRIUS_ARCH_PLANTED")' "$T/main.cyr" || true)
[ "$n" = 1 ] || { echo "FAIL: $G: src/main.cyr predefines CYRIUS_ARCH_X86 $n times (want 1)"; exit 1; }
"$CC" < "$T/main.cyr" > "$T/pcc" 2> "$T/err" || true
chmod +x "$T/pcc"
printf '#ifdef CYRIUS_ARCH_X86\nsyscall(60, 1);\n#endif\n#ifdef CYRIUS_ARCH_PLANTED\nsyscall(60, 42);\n#endif\n' > "$T/c.cyr"
"$T/pcc" < "$T/c.cyr" > "$T/c" 2> "$T/err"; chmod +x "$T/c"
rc=0; "$T/c" || rc=$?
[ "$rc" = 42 ] || { echo "FAIL: $G: the made-up architecture's compiler does not run its programs (rc $rc)"; exit 1; }

# ── refuses ──────────────────────────────────────────────────────────────────────────────────
# `<file> <fn the assert is in> <fn it names>`
find lib -name '*.cyr' | sort | xargs awk '
    FNR == 1 { fn = "-" }
    /^(pub |private )?fn / { fn = $0; sub(/^(pub |private )?fn /, "", fn); sub(/[^A-Za-z0-9_].*/, "", fn) }
    /^ *#assert 0 == 1, "[^ ]* has no arm for this architecture";$/ { m = $0; sub(/^[^"]*"/, "", m); sub(/ .*/, "", m); print FILENAME, fn, m }
' > "$T/ref"
r0=$GATE_FAILS
NR=$(wc -l < "$T/ref" | tr -d ' ')
SK="lib/sakshi.cyr _sk_open _sk_now_ticks _sk_clock_init"
for fn in atomic_load_acquire atomic_store_release atomic_cas atomic_fetch_add atomic_fence _thread_spawn \
    _thread_spawn_detached _tlocal_install thread_local_get thread_local_set dl_setjmp dl_longjmp \
    _regression_sigpipe_hold lib/syscalls.cyr signal_ignore signal_default $SK; do
    [ "$(awk -v f="$fn" '$3 == f' "$T/ref" | wc -l | tr -d ' ')" = 1 ] \
        || bad "refuses: $fn does not refuse an architecture it has no arm for"
done
awk '$2 != $3 && $3 != $1' "$T/ref" > "$T/mis"
while read -r f fn m; do bad "refuses: $f: the refusal in $fn names $m"; done < "$T/mis"
for f in $(awk '{ print $1 }' "$T/ref" | sort -u); do
    printf 'include "%s"\nsyscall(60, 0);\n' "$f" > "$T/r.cyr"
    rc=0; "$T/pcc" < "$T/r.cyr" > "$T/r" 2> "$T/err" || rc=$?
    [ "$rc" != 0 ] && [ ! -s "$T/r" ] || bad "refuses: a build of $f for the made-up architecture exits $rc and writes $(wc -c < "$T/r" | tr -d ' ') bytes"
    for m in $(awk -v f="$f" '$1 == f { print $3 }' "$T/ref"); do
        [ "$(grep -c "^error:$f:[0-9:]* #assert failed: $m has no arm for this architecture" "$T/err" || true)" = 1 ] \
            || bad "refuses: a build of $f does not say that $m has no arm"
    done
done
[ "$GATE_FAILS" = "$r0" ] && ok "refuses: $NR fns of $(awk '{ print $1 }' "$T/ref" | sort -u | wc -l | tr -d ' ') files, each by its name, and no program written"

# ── cyrius's own arms given ──────────────────────────────────────────────────────────────────
# The refusing fns get x86's arm, by the made-up name; so does what gives a file its syscall numbers.
mkdir "$T/t" && cp -R lib "$T/t/lib" && ln -s "$ROOT/tests" "$ROOT/cbt" "$ROOT/src" "$ROOT/programs" "$ROOT/docs" "$T/t/" \
    || { echo "FAIL: $G: cannot copy lib/"; exit 1; }
P='s/^\( *#ifn*def\) CYRIUS_ARCH_X86$/\1 CYRIUS_ARCH_PLANTED/'
for f in syscalls atomic thread thread_local; do sed "$P" "lib/$f.cyr" > "$T/t/lib/$f.cyr"; done
sed "/^fn dl_\(set\|long\)jmp(/,/^}/{$P;}" lib/fdlopen.cyr > "$T/t/lib/fdlopen.cyr"
sed "/^fn _regression_sigpipe_hold(/,/^}/{$P;}" lib/regression.cyr > "$T/t/lib/regression.cyr"

# ── refuses, the folds ───────────────────────────────────────────────────────────────────────
# sakshi alone still has no arm there. A fold that includes it must stop at its four refusals; any other must build.
# The number table that sakshi refuses defines nothing, so each use of a number is an error of its own. Those are
# expected ($T/sk). Any other error is a defect, in sakshi's file too. A misspelt number is found in the last part,
# where sakshi has an arm.
r0=$GATE_FAILS
for m in $SK; do
    printf '%s\n' "^error:lib/sakshi\.cyr:[0-9:]* #assert failed: $m has no arm for this architecture"
done > "$T/sk"
printf '%s\n' "^error:lib/sakshi\.cyr:[0-9:]* undefined variable '_SK_SYS_" >> "$T/sk"
NF=0; NB=0
for f in $(sed -n 's/^| `\(lib\/[^`]*\.cyr\)`.*/\1/p' docs/ecosystem.md); do
    NF=$((NF + 1))
    printf 'include "%s"\nsyscall(60, 0);\n' "$f" > "$T/t/r.cyr"
    rc=0; ( cd "$T/t" && "$T/pcc" < r.cyr ) > "$T/r" 2> "$T/err" || rc=$?
    l=$(grep '^error' "$T/err" | grep -v -f "$T/sk" | head -1 || true)
    [ -z "$l" ] || bad "refuses: $f: $l"
    if [ "$rc" = 0 ] && [ -s "$T/r" ]; then NB=$((NB + 1)); continue; fi
    [ "$rc" != 0 ] && [ ! -s "$T/r" ] || bad "refuses: $f: its build exits $rc and writes $(wc -c < "$T/r" | tr -d ' ') bytes"
    for m in $SK; do
        [ "$(grep -c "^error:lib/sakshi\.cyr:[0-9:]* #assert failed: $m has no arm for this architecture" "$T/err" || true)" = 1 ] \
            || bad "refuses: $f: its build does not say once that $m has no arm"
    done
done
[ "$NF" -ge 13 ] || bad "refuses: docs/ecosystem.md's table names $NF folded files, floor 13"
[ "$GATE_FAILS" = "$r0" ] && ok "refuses: of $NF folded files $NB build and $((NF - NB)) stop at sakshi's four refusals, each once, with no other error but the numbers it refused"

# ── right ────────────────────────────────────────────────────────────────────────────────────
sed "$P" lib/sakshi.cyr > "$T/t/lib/sakshi.cyr"
for t in crossos/fncall_stack_args crossos/fork_allocator_locks crossos/freelist_large_reuse \
    crossos/freelist_thread_safe crossos/regex_shared_program crossos/dynlib_survives_alloc_reset \
    crossos/fdlopen_dynlib_decline crossos/fold_publish_once_fences \
    crossos/thread_local_alloc_concurrent crypto/tls; do
    p="$T/p.${t##*/}"           # a name of its own: the last one's file can still be busy when its process is gone
    t=tests/tcyr/$t.tcyr
    rc=0; ( cd "$T/t" && "$T/pcc" < "$t" ) > "$p" 2> "$T/err" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$p" ]; then bad "right: $t does not build (rc $rc): $(grep -m1 '^error' "$T/err" || true)"; continue; fi
    chmod +x "$p"
    ( cd "$T/t" && TMPDIR="$T" timeout 120 "$p" ) > "$T/out" 2>&1 < /dev/null || rc=$?
    [ "$rc" = 0 ] && ok "right: $t" || bad "right: $t exits $rc: $(grep -m1 'FAIL' "$T/out" || true)"
done

[ "$GATE_ROWS" -ge 14 ] || [ "$GATE_FAILS" != 0 ] || bad "rows: $GATE_ROWS passed, floor 14"
if [ "$GATE_FAILS" = 0 ]; then
    echo "PASS: $G ($GATE_ROWS rows)"
    exit 0
fi
echo "FAIL: $G: $GATE_FAILS failed"
exit 1
