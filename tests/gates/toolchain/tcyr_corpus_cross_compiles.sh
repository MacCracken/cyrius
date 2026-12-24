#!/bin/sh
# Gate: the WHOLE .tcyr corpus compiles for PE, both Mach-O targets, agnos and riscv64 — or the
# file is on that leg's allowlist, and the allowlists only SHRINK (6.6.10; riscv64 6.8.2).
#
# ⛔ WHY. Nothing cross-compiled tests/tcyr outside crossos/. CI's Test (AGNOS) job builds the
# corpus as x86-LINUX binaries (inside an agnosticos container), darwin_syscall_literals_routed.sh
# covers crossos only, and the release gate's cross-OS leg runs crossos only. So a test that did
# not even COMPILE for a target it claims to support was invisible: measured on the 6.6.10 tree,
# 9 files failed for PE, 1 for both Mach-O targets and 37 for agnos. Every one was a missing guard
# or a missing wrapper — `net_v6_connect.tcyr` reached a PRIVATE Linux-peer helper and raw
# SYS_BIND; PE had the listen (0xF033) and RemoveDirectoryW (0xF03B) reroutes but no `sys_listen`
# / `sys_rmdir`; `derive_enum_inside_ifdef.tcyr` defined its enum only under LINUX. The full-corpus
# run on real ecb and ach found the Mach-O one independently.
#
# RULES.
#   * A file that fails to compile on a leg and is NOT on that leg's allowlist is a FAIL: guard it
#     (a named SKIP where the target has no such call) or give the peer its wrapper.
#   * A file ON an allowlist that now compiles is ALSO a FAIL: take it off. That is the ratchet —
#     the lists can only get shorter, so a fix cannot silently regress back under an old entry.
#   * An output that is empty or is not the leg's own (MZ / Mach-O / ELF, and an ELF's machine)
#     counts as a failure: a compiler that exits 0 and writes nothing must not score a pass.
#   * Axis 0 is the anti-vacuous half: a fixture that cannot compile anywhere must FAIL on every
#     leg, and a trivial one must PASS on every leg, or the gate is reading nothing. And every
#     compiler driver has a leg, or is named beside the reason it has none (drv_seen).
#   * The corpus has a FLOOR — an unmatched find (the v6.5.11 flat-glob shape) is a failure, never
#     a green run over zero files.
#
# The cross compilers are BUILT FROM THIS TREE (tests/gates/drivers.inc), never taken from build/ —
# those artifacts are gitignored and routinely stale. The x86 Mach-O and agnos legs are `$CC` with
# CYRIUS_MACHO=1 / CYRIUS_TARGET_AGNOS=1. The cx leg is deliberately absent: cx is not a
# stdlib-complete target (96 corpus files fail there, 26 in crossos) and has its own gates
# (cx_tcyr_runs.sh). CHANGELOG [6.6.10] [6.8.2]
#
# riscv64's list starts empty: every emitter is written (6.8.2) and every file compiles, so one that
# stops at an emitter, or at a library with no riscv64 arm, is a FAIL that quotes the compiler.
#
# MUTATION LEDGER (measured 6.6.10, ~55 s wall): restoring the 6.6.9 net_v6_connect.tcyr and
# derive_enum_inside_ifdef.tcyr → six FAIL rows ([pe] x2, [mx], [ma], [agnos] x2); adding a file
# that compiles (platform/fs.tcyr) to the PE allowlist → "on the pe allowlist but compiles now".
# mutant: riscv64_leg_dropped tests/gates/toolchain/tcyr_corpus_cross_compiles.sh - "LEGS=\"pe mx ma agnos rv\"" => "LEGS=\"pe mx ma agnos\"" -> "no leg covers src/main_riscv64.cyr"
# mutant: machine_not_the_legs tests/gates/toolchain/tcyr_corpus_cross_compiles.sh leg_driver "rv)    echo main_riscv64" => "rv)    echo main_aarch64" -> "axis 0: [rv]"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: tcyr_corpus_cross_compiles: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: tcyr_corpus_cross_compiles: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
. "$ROOT/tests/gates/drivers.inc"
fail() { echo "FAIL: tcyr_corpus_cross_compiles: $1"; exit 1; }

# ── allowlists (paths under tests/tcyr/; one per line; SHRINK ONLY) ───────────────────────────
# PE: a fork + socket-interop TLS suite whose POSIX-only groups are unguarded (the agnos leg lists
# it too; one guard pass serves both).
cat > "$T/allow.pe" <<'EOF'
EOF
: > "$T/allow.mx"
: > "$T/allow.ma"
# agnos: the peer keeps its own arity (1-arg sys_waitpid, length-carrying sys_unlink/sys_lstat) —
# the 6.6.10 default — so Linux-arity test calls need a named-SKIP guard; lane T's bite 13 owns
# that pass and shrinks this list toward empty.
cat > "$T/allow.agnos" <<'EOF'
stdlib/result_stdlib_pass2.tcyr
EOF
: > "$T/allow.rv"

# ── the legs, and the compiler of each, from this tree ─────────────────────────────────────────
LEGS="pe mx ma agnos rv"
leg_driver() {   # the driver a leg compiles with; agnos is src/main.cyr's own, asked for by its variable
    case "$1" in
        pe)    echo main_win ;;
        mx)    echo main_x86_macho ;;
        ma)    echo main_aarch64_macho ;;
        agnos) echo main ;;
        rv)    echo main_riscv64 ;;
    esac
}
SEEN=""
for leg in $LEGS; do
    d=$(leg_driver "$leg")
    drv_emit "$d" "$T" || fail "[$leg] $DRV_WHY"
    SEEN="$SEEN $d"
done

# build_one <leg> <src> <out>  — exit status 0 iff the compile succeeded AND the output is an image of
# the leg's kind. What the compiler said is in <out>.err.
build_one() {
    d=$(leg_driver "$1")
    if [ "$1" = agnos ]; then CYRIUS_TARGET_AGNOS=1 "$T/$d.emit" < "$2" > "$3" 2> "$3.err" || return 1
    else "$T/$d.emit" < "$2" > "$3" 2> "$3.err" || return 1; fi
    [ -s "$3" ] || return 1
    case "$1" in
        pe)      want=4d5a;         got=$(od -An -tx1 -N2 "$3") ;;
        mx | ma) want=cffaedfe;     got=$(od -An -tx1 -N4 "$3") ;;
        agnos)   want=7f454c463e00; got=$(od -An -tx1 -N4 "$3"; od -An -tx1 -j18 -N2 "$3") ;;   # the magic, and e_machine
        rv)      want=7f454c46f300; got=$(od -An -tx1 -N4 "$3"; od -An -tx1 -j18 -N2 "$3") ;;
    esac
    [ "$(printf '%s' "$got" | tr -d ' \n')" = "$want" ]
}

# ── axis 0: the check can tell a failure from a pass on every leg ─────────────────────────────
printf 'fn main(): i64 { return _tcc_no_such_fn(); }\nvar r = main();\nsyscall(60, r);\n' > "$T/never.cyr"
printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$T/always.cyr"
for leg in $LEGS; do
    if build_one "$leg" "$T/never.cyr" "$T/ax0.$leg"; then
        fail "axis 0: [$leg] a program calling an undefined fn compiled clean — this leg cannot see a failure, so every file would score a pass"
    fi
    build_one "$leg" "$T/always.cyr" "$T/ax0.$leg" \
        || fail "axis 0: [$leg] a trivial program did not compile to a $leg binary — the leg is broken, not the corpus"
done
# main compiles the corpus for x86_64 Linux in every test run, the two aarch64 Linux compilers' whole corpus runs on
# pi, and cx has gates of its own (above).
drv_seen tcyr_corpus_cross_compiles $SEEN main main_aarch64 main_aarch64_native main_cx || fail "axis 0: a target has no leg"

# ── the corpus ─────────────────────────────────────────────────────────────────────────────────
find tests/tcyr -name '*.tcyr' | sed 's|^tests/tcyr/||' | sort > "$T/corpus"
N=$(wc -l < "$T/corpus" | tr -d ' ')
[ "$N" -ge 350 ] || fail "only $N .tcyr files found under tests/tcyr (floor 350) — a broken find must not read as a green corpus"

# One background job per leg; each writes its failing files to $T/fail.<leg>, and what the compiler said of
# each to $T/why.<leg>.
run_leg() {
    : > "$T/fail.$1"
    : > "$T/why.$1"
    while read -r f; do
        if build_one "$1" "tests/tcyr/$f" "$T/bin.$1"; then continue; fi
        echo "$f" >> "$T/fail.$1"
        echo "$f $(grep -a -m1 '^error' "$T/bin.$1.err" || echo 'no error, and no image of its kind')" >> "$T/why.$1"
    done < "$T/corpus"
    echo done > "$T/done.$1"
}
for leg in $LEGS; do run_leg "$leg" & done
wait
for leg in $LEGS; do
    [ -f "$T/done.$leg" ] || fail "[$leg] the compile loop did not finish"
done

bad=0
for leg in $LEGS; do
    sort -u "$T/fail.$leg" > "$T/f.$leg"
    sort -u "$T/allow.$leg" > "$T/a.$leg"
    # failing and not allowlisted
    comm -23 "$T/f.$leg" "$T/a.$leg" > "$T/new.$leg"
    # allowlisted and compiling now (or deleted) — the ratchet
    comm -13 "$T/f.$leg" "$T/a.$leg" > "$T/fixed.$leg"
    while read -r f; do
        [ -n "$f" ] || continue
        echo "  FAIL [$leg] tests/tcyr/$f does not compile — guard it (a named SKIP where the target has no such call) or give the peer its wrapper: $(awk -v f="$f" '$1 == f { sub(/^[^ ]* /, ""); print }' "$T/why.$leg")"
        bad=1
    done < "$T/new.$leg"
    while read -r f; do
        [ -n "$f" ] || continue
        echo "  FAIL [$leg] tests/tcyr/$f is on the $leg allowlist but compiles now (or is gone) — remove it from the allowlist in $0 (the lists only shrink)"
        bad=1
    done < "$T/fixed.$leg"
done
[ "$bad" = 0 ] || fail "see the rows above"

lists=""
for leg in $LEGS; do lists="$lists $leg=$(wc -l < "$T/a.$leg" | tr -d ' ')"; done
echo "PASS: tcyr_corpus_cross_compiles ($N files; allowlisted$lists)"
