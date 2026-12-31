#!/bin/sh
# VR-02 (v6.3.22): mutation-fuzz cycc's stdin parser with byte-mutated valid
# sources. cycc parses UNTRUSTED source from stdin (`cat foo.cyr | cycc`), so a
# parser bug on hostile input is a real crash surface. A parser bug = cycc dies by
# SIGNAL or HANGS; a clean compile OR a graceful `error: …` (exit 1) is a PASS.
# Deterministic (fixed LCG seed) so any crash reproduces. Complements `cyrius fuzz`
# (stdlib property tests).
#
# ⛔ v6.5.19 — THIS GATE'S SIGNAL BRANCH HAD NEVER ONCE BEEN REACHABLE, AND IT WAS
# HIDING 40 CRASHES. From v6.3.22 to v6.5.18 the test was `if r.returncode >= 128`,
# written to the SHELL convention (128+N). **Python's `subprocess.run` reports a
# child killed by signal N as a NEGATIVE returncode (-N)** — `-11` for SIGSEGV, never
# 139 — so the comparison was false for every crash that ever occurred, and only the
# TimeoutExpired branch was live. The gate printed "0 crashes" and passed GREEN for
# three minors while `enum` (4 bytes) and `fn` (2 bytes) segfaulted the compiler.
#
# Correct predicate: `r.returncode < 0`. The `>= 128` arm is KEPT alongside it, not
# because Python emits it, but so the check stays correct if this is ever driven
# through a shell wrapper. The first run after the fix found 2 SIGSEGVs at the gate's
# own default ITERS=15, i.e. it would have been RED from the day it was written.
#
# Every crash it found is fixed in v6.5.19 (the include-length ifdef bug): the unconditional EOF clamp in
# PEEKT, `_wd_eof_tick`, the enum/struct/union/generics/match EOF guards, and
# `_ends_guard`. Companion gate: tests/gates/diagnostics/truncated_input_terminates.sh
# covers the truncation axis deterministically rather than by chance.
#
# LESSON WORTH KEEPING, because it is the third of its kind this release: a gate that
# can only ever report success is indistinguishable from a gate that works. Assume
# every gate is vacuous until a SEMANTIC mutation makes it go RED.
#
# PREMISE PAIR (6.7.21, test-suite pass B). "No crash" is the whole verdict, and a compiler that
# never crashes because it never parses anything earns it: a stub that accepted every input and
# emitted nothing PASSED, and so did a stub that refused every input. So, before the fuzz, the
# binary under test must (P1) compile one unmutated corpus seed to a non-empty ELF that runs to
# its assert summary ("N passed, 0 failed", exit 0), and (P2) refuse a known-bad input with exit
# 1 and an `error:` line. It honours $CYCC (CYCC_FUZZ_CC still wins). The fuzz runs even when a
# premise fails, so the crash predicate keeps its own mutation proof. MUTATION (measured):
# scripts/stub-sweep.sh's stub A (accepts all, emits nothing) -> RED on P1 and P2; stub B
# (refuses all) -> RED on P1; build/cycc -> green. CHANGELOG [6.7.21]
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
# CYCC_FUZZ_CC overrides the binary under test. It exists so THIS GATE'S OWN
# PREDICATE can be mutation-proven: point it at a program that dies by SIGSEGV and
# the gate must report a crash. Without the override the predicate is untestable
# except by breaking the real compiler — which is precisely how a dead signal branch
# survived from v6.3.22 to v6.5.18. Verified: a null-store stub gives Python
# returncode -11 (the shell would say 139), `>= 128` alone reports 0 crashes and the
# fixed predicate reports it.
CC="${CYCC_FUZZ_CC:-${CYCC:-$ROOT/build/cycc}}"
[ -x "$CC" ] || { echo "SKIP: no compiler at $CC"; exit 77; }
command -v python3 >/dev/null 2>&1 || { echo "SKIP: python3 unavailable"; exit 77; }

PT=$(mktemp -d) && [ -d "$PT" ] || { echo "FAIL: cycc_parser_fuzz: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$PT"' EXIT
PFAIL=0
# P1: an unmutated seed (the first of the corpus below) compiles to a program that runs to its summary.
PSEED=tests/tcyr/lang/closures.tcyr
prc=0; "$CC" < "$PSEED" > "$PT/seed" 2> "$PT/seed.err" || prc=$?
if [ "$prc" != 0 ] || [ ! -s "$PT/seed" ] || [ "$(head -c 4 "$PT/seed" | od -An -tx1 | tr -d ' \n')" != 7f454c46 ]; then
    echo "  FAIL: P1 premise: the unmutated seed $PSEED did not compile to an ELF (rc $prc, $(wc -c < "$PT/seed") bytes)"
    PFAIL=1
else
    chmod +x "$PT/seed"
    src=0; "$PT/seed" > "$PT/seed.out" 2>&1 || src=$?
    if [ "$src" = 0 ] && grep -qE '^[1-9][0-9]* passed, 0 failed' "$PT/seed.out"; then
        echo "  ok: P1 the unmutated seed compiles and runs to its summary: $(grep -m1 -E ' passed, ' "$PT/seed.out")"
    else
        echo "  FAIL: P1 premise: the unmutated seed's binary exited $src without its 'N passed, 0 failed' summary"
        PFAIL=1
    fi
fi
# P2: a known-bad input is refused, by name.
brc=0; printf 'fn main(): i64 {\n    return (;\n}\n' | "$CC" > "$PT/bad" 2> "$PT/bad.err" || brc=$?
if [ "$brc" = 1 ] && grep -q '^error' "$PT/bad.err"; then
    echo "  ok: P2 a known-bad input is refused: $(grep -m1 '^error' "$PT/bad.err")"
else
    echo "  FAIL: P2 premise: a known-bad input (\`return (;\`) gave exit $brc and $(grep -c '^error' "$PT/bad.err") error line(s), want exit 1 and an error line"
    PFAIL=1
fi

# Iterations per corpus file. The check.sh gate runs a cheap smoke (default 15);
# a real fuzz run is CYCC_FUZZ_ITERS=300 sh tests/gates/diagnostics/cycc_parser_fuzz.sh.
ITERS="${CYCC_FUZZ_ITERS:-15}"

FZ=0
python3 - "$CC" "$ITERS" <<'PY' || FZ=$?
import sys, subprocess, os
cc = sys.argv[1]
iters = int(sys.argv[2])
# Diverse valid seeds: closures, generics, structs, a real program, compiler src.
corpus = [
    "tests/tcyr/lang/closures.tcyr", "tests/tcyr/codegen/struct_local_codegen.tcyr",
    "tests/tcyr/lang/element_typed_array.tcyr", "programs/calc.cyr", "src/common/fn_nodes.cyr",
]
seed = 0x2545F4914F6CDD1D
def rnd():
    global seed
    seed = (seed * 6364136223846793005 + 1442695040888963407) & ((1 << 64) - 1)
    return seed >> 33

runs = 0; crashes = []
for path in corpus:
    if not os.path.exists(path):
        continue
    data = open(path, "rb").read()
    if not data:
        continue
    for _ in range(iters):
        b = bytearray(data)
        for _ in range(rnd() % 12 + 1):
            op = rnd() % 3
            if op == 0 and b:            # bit flip
                p = rnd() % len(b); b[p] ^= (1 << (rnd() % 8))
            elif op == 1 and b:          # byte set
                p = rnd() % len(b); b[p] = rnd() % 256
            elif op == 2:                # truncate
                b = b[:rnd() % (len(b) + 1)]
        runs += 1
        try:
            r = subprocess.run([cc], input=bytes(b), stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, timeout=15)
            # Python reports signal death as NEGATIVE (-N); 128+N is the SHELL
            # convention and never appears here. Testing only `>= 128` made this
            # branch dead code from v6.3.22 to v6.5.18. Both arms, deliberately.
            if r.returncode < 0 or r.returncode >= 128:
                crashes.append((path, r.returncode, len(bytes(b))))
        except subprocess.TimeoutExpired: # hang on hostile input = DoS bug
            crashes.append((path, "TIMEOUT", len(bytes(b))))

print(f"cycc_parser_fuzz: {runs} mutated-input parses; {len(crashes)} crashes")
if crashes:
    for c in crashes[:12]:
        print("  CRASH", c)
    sys.exit(1)
PY
[ "$PFAIL" = 0 ] || echo "FAIL: cycc_parser_fuzz: a premise failed (P1 / P2 above) — the binary under test does not compile and refuse source, so 'no crash' says nothing"
[ "$FZ" = 0 ] || echo "FAIL: cycc_parser_fuzz: the fuzz found crashes (exit $FZ)"
if [ "$PFAIL" != 0 ] || [ "$FZ" != 0 ]; then exit 1; fi
echo "PASS: cycc_parser_fuzz (the binary under test compiles a seed and refuses bad source; no mutated input crashes or hangs it)"
