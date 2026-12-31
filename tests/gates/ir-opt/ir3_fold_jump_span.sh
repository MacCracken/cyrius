#!/bin/sh
# Gate: `ir_const_fold`'s overwrite span must never swallow a following jump.
#
# THE BUG (v6.5.2). `ir_emit` stamps a node's codebuf position from GCP(S) **at call
# time** (src/common/ir.cyr, ir_emit), and every x86 emitter records BEFORE emitting bytes —
# the `_IR_REC0/1/2`-as-first-statement convention — so a node's CP is the START of its
# instruction. `ir_const_fold` depends on exactly that: it overwrites
# `IR_NODE_CP(ni+1) - IR_NODE_CP(ni_a)` bytes and 0x90-fills the remainder
# (src/common/ir.cyr, ir_const_fold).
#
# `EJCC` and `EJMP0` (src/backend/x86/jump.cyr) were the ONLY two emitters that emitted
# bytes first and recorded after, putting their CP at the END of the jump. So whenever a
# foldable constant expression was immediately followed by a jump — the canonical case
# being `return <const-expr>;` in a non-tail position, which emits the value then jmps to
# the epilogue — the span ran 5 (jmp) or 6 (jcc) bytes long and the NOP-fill ERASED THE
# JUMP. Control fell through into the next statement.
#
# Only reachable under CYRIUS_IR=3, which is why default builds were correct and this sat
# unnoticed: it presented as "the IR=3 fixpoint cascade over-eliminates", and the filed
# issue's bisection table pointed at a pass interaction. It is neither a cascade nor a
# fixpoint problem — const_fold ALONE miscompiles.
set -u
unset CYRIUS_POISON   # 6.7.22: this measures the normal build under `CYRIUS_POISON=1 sh scripts/check.sh` too
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: ir3_fold_jump_span: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: ir3_fold_jump_span: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fails=0

check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected $2, got $3"; fails=$((fails + 1)); fi
}

# ── AXIS 1: the minimal repro. A folded constant `return` guarded by an if, then `return 42;`.
# Folding it must not delete the jmp that skips the `return 42`.
# ⚠ 6.7.20 — the filed `return 0 - 1;` no longer reaches the fold: `0 - 1` compiles to `xor eax, eax;
# sub rax, 1` (the constant-operand fold), 6 bytes, and its value needs the 10-byte movabs, so the pass
# leaves it — the axis read 99 with nothing folded. `70000 * 3` (`mov eax, 70000; mov ecx, 3; imul
# rcx`, 13 bytes -> `mov eax, 210000`, the parser's own fold declining past 0xFFFF) is folded, and the
# axis now also asks the "ir:" line for the fold. 6.8.8: the emitters work out every pair of constants of 32 bits
# (x86/opnd.cyr `_kk`), so the left one is wider here.
# Mutation: move either ir_emit call in jump.cyr back below its EB() bytes → RED (6.7.20: EJMP0's -> 139,
# the span's NOP-fill taking the jmp's opcode; 61 when it takes the whole jmp).
cat > "$D/fold.cyr" <<'EOF'
fn f(n) { if (n > 0) { return 0x700000063 & 255; } return 42; }
var x = f(1);
syscall(60, x);
EOF
run() { cat "$D/fold.cyr" | env $1 "$CC" > "$D/f.bin" 2>"$D/f.err"; chmod +x "$D/f.bin" 2>/dev/null; "$D/f.bin" >/dev/null 2>&1; echo $?; }
echo "axis 1 — fold must not erase the following jump (99 = correct, 61 = fell through):"
check "default mode"  99 "$(run CYRIUS_X=0)"
check "CYRIUS_IR=3"   99 "$(run CYRIUS_IR=3)"
check "CYRIUS_IR=3 folds the return's constant" yes "$(grep -q '^ir: .* [1-9][0-9]* folds' "$D/f.err" && echo yes || echo no)"

# ── AXIS 2: the three programs the issue named. All exited 139/139/124 before the fix.
echo "axis 2 — the filed repros under CYRIUS_IR=3 (want 0):"
# v6.5.11: the corpus is in topical subfolders, so resolve by NAME rather than pinning a
# directory — a `find` that matches nothing must fail loudly, not compile empty stdin
# (cycc exits 0 on empty input and emits a runnable binary, which would score 0 = PASS).
for t in alloc_str_extras alloc_collections bigint; do
    src=$(find tests/tcyr -name "$t.tcyr" | head -1)
    if [ -z "$src" ]; then check "$t (source found)" "yes" "no"; continue; fi
    cat "$src" | CYRIUS_IR=3 "$CC" > "$D/$t" 2>/dev/null || true
    # 6.7.22: an empty output runs as an empty shell script and exits 0, the answer wanted here.
    [ -s "$D/$t" ] || { check "$t" 0 "no program (the compile was refused)"; continue; }
    chmod +x "$D/$t" 2>/dev/null
    tx=0; timeout 40 "$D/$t" >/dev/null 2>&1 || tx=$?
    check "$t" 0 "$tx"
done

# ── AXIS 3: the capstone — a CYRIUS_IR=3-built cycc must REPRODUCE the default-built cycc
# byte-identically. Read that precisely: the assertion is about the IR=3-built compiler's
# OUTPUT, not its own bytes. The IR=3-built binary is itself ~4.7 % LARGER (1,182,520 B vs
# 1,129,272 B at v6.5.2) — IR=3 is semantics-preserving here, not size-neutral, and an
# earlier version of this comment wrongly claimed the latter. What the axis proves is the
# strongest available semantics statement on the largest program in the tree. Before the fix
# the IR=3-built compiler rejected its own source with bogus "fn return type must be struct
# or i8/..." errors and emitted 0 bytes.
# 6.7.22: the reference is the compiler under test; a $CYCC that is not src/'s fixpoint yet (one step from a
# changed source) is compared by what it makes of src/ instead. build/cycc itself gets no such second chance,
# however $CYCC spells it (./build/cycc, a symlink, a copy): the bytes are compared, not the path.
echo "axis 3 — an IR=3-built cycc reproduces the default-built one byte-identically (its OWN bytes differ, ~+4.7%):"
cat src/main.cyr | CYRIUS_IR=3 "$CC" > "$D/ir3cc" 2>/dev/null || true
if [ ! -s "$D/ir3cc" ]; then
    echo "  FAIL: CYRIUS_IR=3 produced no compiler"; fails=$((fails + 1))
else
    chmod +x "$D/ir3cc"
    cat src/main.cyr | "$D/ir3cc" > "$D/gen2" 2>/dev/null || true
    same=no
    if cmp -s "$D/gen2" "$CC"; then same=yes
    elif ! cmp -s "$CC" "$ROOT/build/cycc" && "$CC" < src/main.cyr > "$D/gen1" 2>/dev/null && [ -s "$D/gen1" ]; then
        if cmp -s "$D/gen2" "$D/gen1"; then same=yes; fi
    fi
    if [ "$same" = yes ]; then
        echo "  ok: IR=3-built cycc reproduces the default-built one byte-identically"
    else
        echo "  FAIL: IR=3-built cycc does NOT reproduce the default-built one ($(stat -c%s "$D/gen2" 2>/dev/null) B)"
        fails=$((fails + 1))
    fi
fi

# ── AXIS 4: a fold whose span holds a dead-store-eliminated node (CHANGELOG [6.7.15]).
# `r = 0`'s STORE_LOCAL sits between LOAD_IMM(0) and the PUSH of `r + 10`; dead-store
# elimination kills it and the fold skips it. The fold rewrites the span as `mov eax, 10`
# (b8 0a 00 00 00) and must consume the eliminated node with it — left IR_ELIMINATED,
# `ir_apply_lase` NOP-filled its old range, bytes 2-4 of the new mov, the compaction deleted
# them and the next instruction's bytes became the immediate (`b8 0a 50 b8 64` -> SIGSEGV).
# Mutation: drop the `_ir_fold_consume_span` call in ir_const_fold -> 139, the mov RED,
# derive_enum_inside_ifdef 139.
cat > "$D/dse.cyr" <<'EOF'
fn nested(): i64 {
    var r = 0;
    r = r + 10;
    r = r + 100;
    return r;
}
syscall(60, nested());
EOF
rund() { cat "$D/dse.cyr" | env $1 "$CC" > "$D/d.bin" 2>/dev/null; chmod +x "$D/d.bin" 2>/dev/null; "$D/d.bin" >/dev/null 2>&1; echo $?; }
echo "axis 4 — a fold over a dead-store-eliminated node keeps its immediate (110 = correct):"
check "default mode"  110 "$(rund CYRIUS_X=0)"
check "CYRIUS_IR=3"   110 "$(rund CYRIUS_IR=3)"
cat "$D/dse.cyr" | CYRIUS_IR=3 "$CC" > "$D/d.bin" 2>/dev/null || true
mov_ok=no
if [ -s "$D/d.bin" ] && od -An -tx1 -v "$D/d.bin" | tr '\n' ' ' | tr -s ' ' | grep -q ' b8 0a 00 00 00 '; then mov_ok=yes; fi
check "CYRIUS_IR=3: the folded mov eax, 10 is intact (b8 0a 00 00 00)" yes "$mov_ok"
src=$(find tests/tcyr -name "derive_enum_inside_ifdef.tcyr" | head -1)
if [ -z "$src" ]; then check "derive_enum_inside_ifdef (source found)" "yes" "no"
else
    cat "$src" | CYRIUS_IR=3 "$CC" > "$D/dei" 2>/dev/null || true
    if [ ! -s "$D/dei" ]; then check "derive_enum_inside_ifdef compiles under CYRIUS_IR=3" yes no
    else
        chmod +x "$D/dei"
        dx=0; timeout 40 "$D/dei" >/dev/null 2>&1 || dx=$?
        check "derive_enum_inside_ifdef under CYRIUS_IR=3" 0 "$dx"
    fi
fi

# ── RESIDUAL: NONE. This block used to name eight surviving default-vs-IR=3 mismatches.
# All eight are closed: switch_dispatch at v6.5.5; float / math_inverse_trig /
# math_pack_integration fell out of the band-B block-cap raise and were confirmed passing at
# v6.5.27; and the last four — subword_signed_load, types, const_chained_multiply_fold,
# field_name_shadows_global — at v6.5.34, where they bisected to three root causes, one per
# pass. Re-derived on the full 282-file corpus at v6.5.34: ZERO divergences in exit code AND
# stdout. The ceiling assertion now lives in tests/gates/ir-opt/ir3_substrate_correctness.sh
# (axis 5, CYRIUS_IR3_FULL=1). Do not re-add a residual list here without re-deriving it.

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: ir3-fold-jump-span — const-fold preserves following jumps; IR=3 output is byte-correct"
    exit 0
fi
echo "FAIL: ir3-fold-jump-span — $fails assertion(s) failed"
exit 1
