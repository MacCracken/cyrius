#!/bin/sh
# check: serial — it runs a worker pool of its own (half the CPUs, at most 8): 1,700 programs compiled and run twice, 500 on three more targets
# tests/gates/ir-opt/generated_programs.sh — 6.8.7
#
# GENERATED PROGRAMS GIVE WHAT THEIR MODEL SAYS, IN THE DEFAULT BUILD AND UNDER CYRIUS_IR=3 + CYRIUS_DCE=1.
# programs/dev/oracle.cyr makes each program from a seed, together with what it must print, compiles it and compares. The
# corpus gate (ir3_dce_corpus.sh) holds the shapes somebody thought of. This one holds the others: both CYRIUS_IR=3
# defects of 6.8.5 were in no file of this repository. For more seeds: `cyrius run programs/dev/oracle.cyr` (its header).
#
#   T  the tool builds with this tree's compiler
#   D  the digest of 600 texts and expectations is the pinned one. The generator and its model are compiled by the compiler
#      they judge; a compiler that gets THEM wrong changes the digest. The pins came from another implementation of both
#      (Python), run once, byte for byte the same. A change of the generator changes them on purpose: `--digest` prints the new
#      ones, and they are right only if the rows below stay green under the compiler of the release before.
#   A  anti-vacuous: a planted compiler that turns one `* 31` of the program into `* 33` is wrong in every program
#   X  x86_64, default and CYRIUS_IR=3 + CYRIUS_DCE=1: the four profiles, no wrong result
#   C  aarch64 and riscv64 (qemu) and cx (cxvm), built from src/: no wrong result. A target that cannot run is named, and the
#      gate then exits 77
#
# The three mutants are CYRIUS_IR=3's defects of 6.8.0 and 6.8.6, put back. Others were planted by hand on 2026-12-29; the
# first of `X norm`'s 1,000 seeds that each one fails: a jump to a seam of two removed runs 860, the store of a callee 185,
# a store read through a pointer 1, a fold before a conditional jump 173, a fold over a removed node 191, a fold of a signed
# shift 1, of a 32-bit constant 14; in the default build: a register's interval not extended over its loop 1, a float's 2, a
# local with its address taken in a register 3, a save trimmed that is needed 1, a reload dropped after a jump lands 43.
# `X div`: / and % by a constant with a wrong bias, sign or shift, each before seed 44.
# mutant: seam src/common/ir.cyr _wp_shift "    if (o < l) { l = o; }\n" => "" -> "X norm"
# mutant: cind src/common/ir.cyr ir_dead_store_capped "elif (oj == IR_CALL_INDIRECT) { j = count; }" => "elif (oj == IR_CALL_INDIRECT) { j = j + 1; }" -> "X norm"
# mutant: dseptr src/common/ir.cyr ir_dead_store_capped "elif (_ir_reads_mem(oj) == 1) { j = count; }" => "elif (_ir_reads_mem(oj) == 1) { j = j + 1; }" -> "X norm"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=generated_programs
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
cd "$ROOT" || exit 1
fails=0; rows=0; skips=0
ok()  { rows=$((rows + 1)); echo "  ok   $1"; }
bad() { rows=$((rows + 1)); fails=$((fails + 1)); echo "  FAIL $1"; }
J=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)
case "$J" in ''|*[!0-9]*) J=2 ;; esac
J=$((J / 2)); [ "$J" -gt 8 ] && J=8; [ "$J" -lt 1 ] && J=1
J=${GP_JOBS:-$J}

# ── T ────────────────────────────────────────────────────────────────────────────────────────────
mkdir -p "$T/bin"
cp "$CC" "$T/bin/cycc"
if "$CC" < programs/dev/oracle.cyr > "$T/oracle" 2> "$T/oracle.err" && [ -s "$T/oracle" ]; then
    chmod +x "$T/oracle"; ok "T programs/dev/oracle.cyr builds"
else bad "T programs/dev/oracle.cyr does not build: $(grep -m1 '^error' "$T/oracle.err")"; echo "FAIL: $G: $fails of $rows row(s) red"; exit 1; fi
_or() { CYRIUS_REPO="$ROOT" "$T/oracle" --cc "$T/bin/cycc" --out "$T/w" --jobs "$J" "$@" 2>&1; }

# ── D: <profile> <last seed> <digest> ────────────────────────────────────────────────────────────
while read -r p n want; do
    got=$(CYRIUS_REPO="$ROOT" "$T/oracle" --prof "$p" --digest 1 "$n" 2>&1) || got="exit $? $got"
    if [ "$got" = "$want" ]; then ok "D $p: seeds 1 to $n are the pinned texts and expectations"
    else bad "D $p: seeds 1 to $n give digest $got, pinned $want — the generator changed, or this compiler gets it wrong"; fi
done <<'EOF'
norm 300 c1453483d32bfc3a
loop 100 5d237f91f1a6818e
trap 100 89195b873c4fa2f1
div 100 819e52d69f4704d4
EOF

# ── A ────────────────────────────────────────────────────────────────────────────────────────────
mkdir -p "$T/planted"
cat > "$T/planted/cycc" <<EOF
#!/bin/sh
sed 's/h = h \* 31/h = h * 33/' | exec "$CC"
EOF
chmod +x "$T/planted/cycc"
arc=0; a=$(CYRIUS_REPO="$ROOT" "$T/oracle" --cc "$T/planted/cycc" --out "$T/w" --jobs "$J" --prof div --modes x86 1 8 2>&1) || arc=$?
al=$(echo "$a" | tail -n 1)
if [ "$arc" = 1 ] && [ "$al" = "RAN d 1 8: x86:8 WRONG 8 x86:8" ]; then ok "A a planted compiler is wrong in 8 of 8 programs"
else bad "A a planted compiler: exit $arc, '$al' (want exit 1, 8 of 8 wrong)"; fi

# ── X / C: _part <row> <seeds> <option>... ───────────────────────────────────────────────────────
_part() {
    pr=$1; pn=$2; shift 2
    prc=0; po=$(_or "$@" 1 "$pn") || prc=$?
    pl=$(echo "$po" | tail -n 1)
    case "$pl" in *" WRONG 0") [ "$prc" = 0 ] && { ok "$pr: $pl"; return; } ;; esac
    echo "$po" | grep -v '^RAN ' | head -n 5 | sed 's/^/         /' || true
    bad "$pr: exit $prc, $pl (repeat one: cyrius run programs/dev/oracle.cyr $(echo "$*" | sed 's/--jobs [0-9]*//') --reduce <seed>)"
}
_part "X norm" 1000 --modes x86,x86.3d
_part "X loop" 300 --prof loop --modes x86,x86.3d
_part "X trap" 200 --prof trap --modes x86,x86.3d
_part "X div"  200 --prof div --modes x86,x86.3d

M=""
_fork() {   # <mode> <main file> <name> <runner>
    if ! command -v "$4" > /dev/null 2>&1; then echo "  SKIP C $1: no $4"; skips=$((skips + 1)); return; fi
    if "$CC" < "src/$2" > "$T/bin/$3" 2> /dev/null && [ -s "$T/bin/$3" ]; then chmod +x "$T/bin/$3"; M="$M,$1"
    else bad "C $1: src/$2 did not build"; fi
}
_fork a64 main_aarch64.cyr cycc_aarch64 qemu-aarch64
_fork rv main_riscv64.cyr cycc_riscv64 qemu-riscv64
if "$CC" < programs/cxvm.cyr > "$T/bin/cxvm" 2> /dev/null && [ -s "$T/bin/cxvm" ]; then
    chmod +x "$T/bin/cxvm"; _fork cx main_cx.cyr cycc_cx sh
else bad "C cx: programs/cxvm.cyr did not build"; fi
M=${M#,}
if [ -n "$M" ]; then
    _part "C norm" 300 --modes "$M"
    _part "C trap" 100 --prof trap --modes "$M"
    _part "C div" 100 --prof div --modes "$M"
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G: $fails of $rows row(s) red"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: $G — $skips target(s) could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G ($rows rows: generated programs give what their model says, in the default build and under CYRIUS_IR=3 + CYRIUS_DCE=1)"
exit 0
