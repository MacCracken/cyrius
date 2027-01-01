#!/bin/sh
# check: serial — it runs a worker pool of its own (half the CPUs, at most 8): 3,100 programs compiled and run twice, 1,000 on two or three more targets
# tests/gates/codegen/generated_programs.sh — 6.8.7
#
# GENERATED PROGRAMS GIVE WHAT THEIR MODEL SAYS, IN THE DEFAULT BUILD AND UNDER CYRIUS_RELEASE=1 + CYRIUS_DCE=1.
# programs/dev/oracle.cyr makes each program from a seed, together with what it must print, compiles it and compares. The
# corpus gate (release_dce_corpus.sh) holds the shapes somebody thought of. This one holds the others: two miscompiles of
# 6.8.5's CYRIUS_IR=3 were in no file of this repository. For more seeds: `cyrius run programs/dev/oracle.cyr` (its header).
#
#   T  the tool builds with this tree's compiler
#   D  the digest of 1,100 texts and expectations is the pinned one. The generator and its model are compiled by the
#      compiler they judge; a compiler that gets THEM wrong changes the digest. The pins came from another implementation
#      of both (Python), byte for byte the same over some thousand seeds. A change of the generator changes them on
#      purpose: `--digest` prints the new ones, and they are right only if the rows below stay green under the compiler
#      of the release before.
#   G  tests/tcyr/crossos/generated_programs.tcyr is what `--test` writes for the list in its own header: nobody edited
#      it, and it did not fall behind the generator
#   A  anti-vacuous: a planted compiler that turns one `* 31` of the program into `* 33` is wrong in every program
#   R  --reduce shrinks a program that the planted compiler gets wrong to its last lines, and it reads --timeout
#   X  x86_64, default and CYRIUS_RELEASE=1 + CYRIUS_DCE=1: the profiles, no wrong result
#   C  aarch64 and riscv64 (qemu) and cx (cxvm, which has no coroutines), built from src/: no wrong result. A target that
#      cannot run is named, and the gate then exits 77
#   F  fns that reach their `}` without a `return` hand back 0
#   N  6.8.8: programs that nobody has seen, for the first seed is the clock's, with whole fns written again (CYRIUS_RELEASE=1,
#      src/common/fn_nodes.cyr): plain, CYRIUS_DCE=1, CYRIUS_PIE=1 and as an Intel macOS program. Every defect of that pass
#      which the corpus does not see was found by such programs, one in some thousand. A red row names the seed: --reduce it
#   N edges   300 new programs of programs/dev/edges.cyr in the same modes: what crosses the edge of a fn, or of a replayed
#      `#inline` body. They have no model; the default build's output is what they have to print. Half of them were wrong on
#      a state of that pass that got 20,100 of the others right
#
# WHICH PROFILE SEES WHAT, of the defects planted by hand on 2026-12-29 (the first seed that fails). norm, CYRIUS_IR=3 (gone
# since 6.8.8): a jump to a seam of two removed runs 860, the store of a callee 185, a store read through a pointer 1, a fold before a
# conditional jump 173, a fold over a removed node 191, a fold of a signed shift 1, of a 32-bit constant 14; norm, the
# default build: a register's interval not extended over its loop 1, a float's 2, a local with its address taken in a
# register 3, a save trimmed that is needed 1, a reload dropped after a jump lands 43. div: / and % by a constant with a
# wrong bias, sign or shift, each before seed 44. wide, and norm does not see them in 300 seeds: a backend that writes the
# last word before a push again though a branch skips it (after a quotient 3, a u128 comparison 19, an if-expression 40,
# all on riscv64), a u128 comparison by its low halves 2 or signed 2, a by-value struct that the callee does not copy 6,
# the second word of a 16-byte result lost 1, a defer that spoils the second of two results 3 or does not run 1, a missing
# 0 at the end of a fn of two results 12, a compare-and-swap's answer 5. coro: the words kept over an `await` in the wrong
# order 3, the awaited value lost 2.
# And a real one, 6.7.23's to 6.8.6's: a defer that was not reached ran after an inlined call, wide 363 and 673 (repaired in
# 6.8.7; crossos/defer_every_return_path.tcyr has its rows).
# mutant: interval_ends_in_its_loop src/frontend/parse/fn/def.cyr - "_ra_loop_extend(&be_t, &be_s, be_n, iv_f, load64(&ra_last + iv_li * 8), ra_end));" => "load64(&ra_last + iv_li * 8));" -> "X norm"
# mutant: quotient_landing src/backend/riscv64/emit.cyr _bow_div "    _fx_lbl = GCP(S);    # the bnez lands here (common/operand_words.cyr)\n" => "" -> "C wide"
# mutant: byval_not_copied src/frontend/parse/fn/ret_agg.cyr _sptr_params_localize "{ if (_pending_coro == 0) {" => "{ if (_pending_coro == 5) {" -> "X wide"
# mutant: await_order src/frontend/parse/expr/stamp.cyr _await_unspill "        EFLLOAD(S, s0 + i);" => "        EFLLOAD(S, s0 + d - 1 - i);" -> "X coro"
# mutant: rdx_not_spent src/backend/x86/fn_write.cyr _fz_clobn "if (op == FZ_DIV || op == FZ_MOD || op == FZ_MULH) { return _fz_spend(i, 5); }" => "if (op == FZ_DIV || op == FZ_MOD || op == FZ_MULH) { return _fz_spend(i, 1); }" -> "N div"
# mutant: f64_in_xmm0_alone src/backend/x86/fn_read.cyr _fz_insreg " && _fz_isret(_z(Z_P) + n) == 0) {" => ") {" -> "N edges"
# mutant: stack_off_by_eight src/backend/x86/fn_write.cyr _fz_odd "    return (n + _z(Z_BARE) + 1) & 1;" => "    return (n + _z(Z_BARE)) & 1;" -> "N edges"
# mutant: own_slot_of_a_wide_local src/common/fn_nodes.cyr _fz_taint "if (s >= 0 && s < 256) { store8(_fzs + Z_MEMNOW + s, load8(_fzs + Z_MEMNOW + s) | 1); }" => "" -> "N wide"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$PWD/$CC" ;; esac
G=generated_programs
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2>/dev/null || true
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/drivers.inc"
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
if "$CC" < programs/dev/edges.cyr > "$T/edges" 2> "$T/edges.err" && [ -s "$T/edges" ]; then
    chmod +x "$T/edges"; ok "T programs/dev/edges.cyr builds"
else bad "T programs/dev/edges.cyr does not build: $(grep -m1 '^error' "$T/edges.err")"; fi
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
wide 300 6edbd6310fcb88f7
coro 100 2eae8dd07ebea594
fall 100 f9dbe2e86cb7a789
EOF

# ── G ────────────────────────────────────────────────────────────────────────────────────────────
F=tests/tcyr/crossos/generated_programs.tcyr
l=$(sed -n 's/^#   cyrius run programs\/dev\/oracle\.cyr --test //p' "$F" 2>/dev/null)
if [ -z "$l" ]; then bad "G $F names no list to write it from"
elif CYRIUS_REPO="$ROOT" "$T/oracle" --test "$l" > "$T/test.tcyr" 2> "$T/test.err" && cmp -s "$T/test.tcyr" "$F"; then
    ok "G $F is what --test writes"
else bad "G $F is not what --test $l writes $(head -n 1 "$T/test.err") (write it again: cyrius run programs/dev/oracle.cyr --test $l)"; fi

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

# ── R ────────────────────────────────────────────────────────────────────────────────────────────
rrc=0; r=$(CYRIUS_REPO="$ROOT" "$T/oracle" --cc "$T/planted/cycc" --out "$T/w" --prof wide --modes x86 --reduce 1 2>&1) || rrc=$?
rn=$(grep -c '' "$T/w/reduced.cyr" 2>/dev/null) || rn=0
if [ "$rrc" = 1 ] && [ "$rn" -gt 0 ] && [ "$rn" -le 70 ] && grep -q 'h = h \* 31' "$T/w/reduced.cyr"; then ok "R --reduce leaves the planted defect and $rn lines"
else bad "R --reduce: exit $rrc, $rn lines (want exit 1, at most 70 with the planted line): $(echo "$r" | tail -n 1)"; fi
rrc=0; r=$(CYRIUS_REPO="$ROOT" "$T/oracle" --cc "$T/planted/cycc" --out "$T/w" --modes x86 --timeout x --reduce 1 2>&1) || rrc=$?
if [ "$rrc" = 2 ] && [ "$r" = "oracle: not a number: x" ]; then ok "R --reduce reads --timeout"
else bad "R --reduce with --timeout x: exit $rrc, $(echo "$r" | tail -n 1) (want exit 2: not a number)"; fi

# ── X / C: _part <row> <seeds> <option>..., from seed $P1 on ─────────────────────────────────────
P1=1
_part() {
    pr=$1; pn=$2; shift 2
    prc=0; po=$(_or "$@" "$P1" $((P1 + pn - 1))) || prc=$?
    pl=$(echo "$po" | tail -n 1)
    case "$pl" in *" WRONG 0") [ "$prc" = 0 ] && { ok "$pr: $pl"; return; } ;; esac
    echo "$po" | grep -v '^RAN ' | head -n 5 | sed 's/^/         /' || true
    bad "$pr: exit $prc, $pl (repeat one: cyrius run programs/dev/oracle.cyr $(echo "$*" | sed 's/--jobs [0-9]*//') --reduce <seed>)"
}
_part "X norm" 1000 --modes x86,x86.rd
_part "X loop" 300 --prof loop --modes x86,x86.rd
_part "X trap" 200 --prof trap --modes x86,x86.rd
_part "X div"  200 --prof div --modes x86,x86.rd
_part "X wide" 1000 --prof wide --modes x86,x86.rd
_part "X coro" 200 --prof coro --modes x86,x86.rd

# each compiler of drivers.inc's table that runs here and writes for another machine: cycc_aarch64 for main_aarch64, as
# the tool looks for it. A driver the tool has no mode for makes the rows below red, by name
M=""
mkdir -p "$T/drv"
for d in $(drivers host=linux-x86_64 backend!=x86); do
    rc=0; drv_leg "$d" "$T/drv" || rc=$?
    case $rc in
        0) ln -s "$T/drv/$d" "$T/bin/cycc${d#main}"; M="$M,$(drv "$d" label)" ;;
        77) echo "  SKIP C $(drv "$d" label): $DRV_WHY"; skips=$((skips + 1)) ;;
        *) bad "C $d: $DRV_WHY" ;;
    esac
done
if "$CC" < programs/cxvm.cyr > "$T/bin/cxvm" 2> /dev/null && [ -s "$T/bin/cxvm" ]; then chmod +x "$T/bin/cxvm"
else bad "C cx: programs/cxvm.cyr did not build"; fi
M=${M#,}
N=$(echo "$M" | sed 's/,*cx$//')
if [ -n "$M" ]; then
    _part "C norm" 300 --modes "$M"
    _part "C trap" 100 --prof trap --modes "$M"
    _part "C div" 100 --prof div --modes "$M"
    _part "C wide" 300 --prof wide --modes "$M"
fi
if [ -n "$N" ]; then _part "C coro" 100 --prof coro --modes "$N"; fi

# ── N: new programs, whole fns written again ─────────────────────────────────────────────────────
P1=$(($(date +%s) * 1000))
if "$CC" < tests/fixtures/darwin_x86_run.cyr > "$T/dxr" 2> /dev/null && [ -s "$T/dxr" ]; then chmod +x "$T/dxr"
else bad "N tests/fixtures/darwin_x86_run.cyr does not build"; fi
while read -r p n; do _part "N $p" "$n" --prof "$p" --modes x86.r,x86.rd,pie.r,mx.r --dxr "$T/dxr"; done <<'EOF'
norm 200
loop 100
trap 40
div 100
wide 200
coro 20
fall 60
EOF
prc=0; po=$(CYRIUS_REPO="$ROOT" "$T/edges" --cc "$T/bin/cycc" --out "$T/w" --jobs "$J" --modes x86.r,x86.rd,pie.r,mx.r --dxr "$T/dxr" "$P1" $((P1 + 299)) 2>&1) || prc=$?
pl=$(echo "$po" | tail -n 1)
case "$prc $pl" in
    "0 "*" programs 300 results 1200 stopped "[0-9]" WRONG 0" | "0 "*" programs 300 results 1200 stopped "[0-9][0-9]" WRONG 0") ok "N edges: $pl" ;;
    *) echo "$po" | grep -v '^RAN ' | head -n 5 | sed 's/^/         /' || true
       bad "N edges: exit $prc, $pl (repeat one: cyrius run programs/dev/edges.cyr <seed> <seed>)" ;;
esac
P1=1

# ── F ────────────────────────────────────────────────────────────────────────────────────────────
_part "F x86_64" 200 --prof fall --modes x86,x86.rd
if [ -n "$M" ]; then _part "F others" 100 --prof fall --modes "$M"; fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G: $fails of $rows row(s) red"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: $G — $skips target(s) could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G ($rows rows: generated programs give what their model says, in the default build and under CYRIUS_RELEASE=1 + CYRIUS_DCE=1)"
exit 0
