#!/bin/sh
# riscv64_asm_arms.sh — 6.8.1
#
# EVERY riscv64 `asm { }` BLOCK OF lib/ IS THE INSTRUCTIONS ITS COMMENTS NAME.
#
# WHY. The blocks are raw bytes: the atomics, the two thread starts, the thread pointer, setjmp / longjmp, f64_fma, and
# bayan's two divisions (6.8.8). A
# wrong byte in one is a lost update, a thread that starts nowhere or a register that comes back changed, and most of
# them pass a test on an emulator, which reorders nothing. So the bytes are held to a table an assembler wrote.
#
# THE TABLE, tests/data/riscv64_asm_arms.txt: one line an instruction, `<file>:<fn> <word> <text>`. The word is llvm-mc's
# for the text, never read back from lib/. `param_load(a1, 0)` stands with the word a compiler must write for it, `ld a1,
# -8(s0)`: s0 is the frame pointer, and slot k is at -8(k + 1). After a change to a block:
#   sh tests/gates/platform/riscv64_asm_arms.sh --write      the texts of lib/'s comments, assembled (needs llvm-mc)
#
# Rows:
#   bytes   each instruction of each block is the table's word, and its comment the table's text; both ways round, so a
#           block the table does not have and a table line no block has are red
#   slots   a block that stores to a frame slot stores to `ret` (f64_fma's is the f64 `r`, bayan's `result`), the first local after its
#           fn's parameters, and no param_load is past them: a parameter added to one of these fns moves the slot
#   table   llvm-mc writes the table's words for the table's texts (without llvm-mc this row alone is skipped, by name)
#
# WHAT ONLY THE BYTES CATCH. Eight harts of an Orange Pi RV2 (in order, X60), 6 million rounds a shape: without its fence
# atomic_store_release breaks a message pass (30), without `rw, rw` atomic_fence a store-buffer test (2,753), without
# `.aqrl` atomic_fetch_add a message pass (823). Without atomic_load_acquire's fence, or the CAS's `.aq` or `.rl`, that
# core breaks nothing: the ISA allows it, and a core that reorders loads would. Those three are held here alone.
#
# MUTATION (programs/dev/mutate.cyr runs these):
# mutant: acquire_fence_gone lib/atomic.cyr atomic_load_acquire "0x0F; 0x00; 0x30; 0x02;" => "0x13; 0x00; 0x00; 0x00;" -> "bytes: lib/atomic.cyr:atomic_load_acquire"
# mutant: release_fence_acquires lib/atomic.cyr atomic_store_release "0x0F; 0x00; 0x10; 0x03;" => "0x0F; 0x00; 0x30; 0x02;" -> "bytes: lib/atomic.cyr:atomic_store_release"
# mutant: release_after_store lib/atomic.cyr atomic_store_release "        0x0F; 0x00; 0x10; 0x03;        # fence rw, w\n        0x23; 0x30; 0xB5; 0x00;        # sd a1, 0(a0)\n" => "        0x23; 0x30; 0xB5; 0x00;        # sd a1, 0(a0)\n        0x0F; 0x00; 0x10; 0x03;        # fence rw, w\n" -> "bytes: lib/atomic.cyr:atomic_store_release"
# mutant: cas_not_acquire lib/atomic.cyr atomic_cas "0xAF; 0x36; 0x05; 0x14;" => "0xAF; 0x36; 0x05; 0x10;" -> "bytes: lib/atomic.cyr:atomic_cas"
# mutant: cas_not_release lib/atomic.cyr atomic_cas "0x2F; 0x37; 0xC5; 0x1A;" => "0x2F; 0x37; 0xC5; 0x18;" -> "bytes: lib/atomic.cyr:atomic_cas"
# mutant: add_relaxed lib/atomic.cyr atomic_fetch_add "0x2F; 0x35; 0xB5; 0x06;" => "0x2F; 0x35; 0xB5; 0x00;" -> "bytes: lib/atomic.cyr:atomic_fetch_add"
# mutant: fence_writes_only lib/atomic.cyr atomic_fence "0x0F; 0x00; 0x30; 0x03;" => "0x0F; 0x00; 0x10; 0x01;" -> "bytes: lib/atomic.cyr:atomic_fence"
# mutant: comment_wrong lib/thread_local.cyr _tlocal_install "# mv tp, a0" => "# mv gp, a0" -> "bytes: lib/thread_local.cyr:_tlocal_install"
# mutant: line_gone lib/fdlopen.cyr dl_longjmp "        0x83; 0x3D; 0x05; 0x06;    # ld s11, 96(a0)\n" => "" -> "bytes: lib/fdlopen.cyr:dl_longjmp"
# mutant: param_moves_ret lib/thread.cyr _thread_spawn "fn _thread_spawn(flags, child_stack, t, tls): i64 {" => "fn _thread_spawn(flags, child_stack, t, tls, more): i64 {" -> "slots: lib/thread.cyr:_thread_spawn"
# mutant: fma_toward_zero lib/math.cyr f64_fma "0x43; 0x70; 0x10; 0x12;" => "0x43; 0x10; 0x10; 0x12;" -> "bytes: lib/math.cyr:f64_fma"
# mutant: table_word_wrong tests/data/riscv64_asm_arms.txt - "lib/thread.cyr:_thread_spawn 01010113 addi" => "lib/thread.cyr:_thread_spawn 01010193 addi" -> "table: lib/thread.cyr:_thread_spawn"
# mutant: remainder_is_quotient lib/bayan.cyr bayan_u128_divmod "0x33; 0x77; 0xC7; 0x02;" => "0x33; 0x57; 0xC7; 0x02;" -> "bytes: lib/bayan.cyr:bayan_u128_divmod"
# mutant: branch_to_another_label lib/bayan.cyr bayan_u64_mulmod "# S4:  srli  t0, a2, 62" => "# S5:  srli  t0, a2, 62" -> "bytes: lib/bayan.cyr:bayan_u64_mulmod"
# CHANGELOG [6.8.1] [6.8.8]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_asm_arms
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
TBL=tests/data/riscv64_asm_arms.txt
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# `<file>:<fn> <parameters> <ret: 1 or 0> <word | -> <text>`, one line an instruction, of every asm block that stands
# under `#ifdef CYRIUS_ARCH_RISCV64` (or `#ifplat riscv64`). A line that is neither a param_load nor four bytes with
# a comment is `?`. Spaces that line a comment up are one space here: `#      divu  a0, a4, a2     ; q.hi` is `divu a0, a4, a2`.
find lib -name '*.cyr' | sort | xargs awk '
    function on_rv(   i) { for (i = 1; i <= d; i++) if (st[i] == 1) return 1; return 0 }
    function hexv(h,   i, v) { v = 0; for (i = 1; i <= length(h); i++) v = v * 16 + index("0123456789ABCDEF", substr(h, i, 1)) - 1; return v }
    FNR == 1 { d = 0; fn = "-"; np = 0; ret = 0; inb = 0 }
    /^(pub |private )?fn / {
        fn = $0; sub(/^(pub |private )?fn /, "", fn); a = fn
        sub(/[^A-Za-z0-9_].*/, "", fn)
        sub(/^[^(]*\(/, "", a); sub(/\).*/, "", a); gsub(/[ \t]/, "", a)
        np = (a == "") ? 0 : split(a, x, ","); ret = 0
    }
    /^ *var (ret = 0|result = 0|r: f64 = 0\.0);/ { ret = 1 }
    /^ *#if/ { d++; st[d] = ($0 ~ /^ *#(ifdef +CYRIUS_ARCH_RISCV64|ifplat +riscv64) *$/) ? 1 : 0; next }
    /^ *#else/ { st[d] = 0; next }
    /^ *#end(if|plat)/ { d--; next }
    !on_rv() { next }
    /^ *asm \{/ { inb = 1; if ($0 ~ /\}/) { print FILENAME ":" fn, np, ret, "?", $0; inb = 0 } next }
    inb && /^ *\}/ { inb = 0; next }
    inb {
        l = $0; sub(/^ */, "", l)
        if (l == "" || l ~ /^#/) next
        if (l ~ /^param_load\([at][0-7], [0-9]+\);/) { sub(/;.*/, "", l); print FILENAME ":" fn, np, ret, "-", l; next }
        if (l !~ /^0x[0-9A-F][0-9A-F]; 0x[0-9A-F][0-9A-F]; 0x[0-9A-F][0-9A-F]; 0x[0-9A-F][0-9A-F]; +# +[^ ]/) { print FILENAME ":" fn, np, ret, "?", l; next }
        w = tolower(substr(l, 21, 2) substr(l, 15, 2) substr(l, 9, 2) substr(l, 3, 2))
        sub(/^[^#]*# +/, "", l); sub(/ *;.*/, "", l); gsub(/ +/, " ", l)
        print FILENAME ":" fn, np, ret, w, l
    }
' > "$T/src"

# The words llvm-mc gives the texts of `<file>:<fn> .. <text>` lines ($1; the text is from field $2 on), one a line.
# Each instruction is a word (no compressed form), and a block uses each label number for itself. So does it a label with a
# name, S1 or L2: the block's number goes before it.
words() {
    awk -v k="$2" '$1 != fn { fn = $1; b++ }
      { s = $0; for (i = 1; i < k; i++) sub(/^[^ ]+ /, "", s)
        if (s ~ /^param_load\(/) { r = s; sub(/^param_load\(/, "", r); n = r; sub(/,.*/, "", r); sub(/^[^,]*, /, "", n); sub(/\).*/, "", n)
            s = "ld " r ", " (-8 * (n + 1)) "(s0)" }
        o = ""
        while (match(s, /[A-Z][0-9]+/)) { o = o substr(s, 1, RSTART - 1) ".L" b "_" substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH) }
        print o s }' "$1" > "$T/s.s"
    llvm-mc --triple=riscv64 -mattr=+m,+a,+f,+d -filetype=obj -o "$T/s.o" "$T/s.s" 2> "$T/mc.err" || return 1
    llvm-objdump -d --triple=riscv64 "$T/s.o" 2>/dev/null | awk '/^ *[0-9a-f]+: [0-9a-f]+/ { print $2 }'
}
have_mc=0
if command -v llvm-mc > /dev/null 2>&1 && command -v llvm-objdump > /dev/null 2>&1; then have_mc=1; fi

if [ "${1:-}" = --write ]; then
    [ "$have_mc" = 1 ] || { echo "$G: --write needs llvm-mc and llvm-objdump on PATH"; exit 1; }
    if grep -q '^[^ ]* [0-9]* [01] ? ' "$T/src"; then grep '^[^ ]* [0-9]* [01] ? ' "$T/src"; echo "$G: not an instruction with its comment"; exit 1; fi
    words "$T/src" 5 > "$T/w" || { cat "$T/mc.err"; exit 1; }
    [ "$(wc -l < "$T/w")" = "$(wc -l < "$T/src")" ] || { echo "$G: llvm-mc wrote $(wc -l < "$T/w") words for $(wc -l < "$T/src") lines"; exit 1; }
    { echo "# The riscv64 instructions of lib/'s asm blocks, each word llvm-mc's for its text. Written by"
      echo "# tests/gates/platform/riscv64_asm_arms.sh --write, which says what it is for."
      awk 'NR == FNR { w[NR] = $0; next } { k = $1; s = $0; sub(/^[^ ]+ [^ ]+ [^ ]+ [^ ]+ /, "", s); print k, w[FNR], s }' "$T/w" "$T/src"
    } > "$TBL"
    echo "$G: $TBL: $(wc -l < "$T/w" | tr -d ' ') instructions"
    exit 0
fi

grep -v '^#' "$TBL" > "$T/tbl" || true

# ── bytes ────────────────────────────────────────────────────────────────────────────────────
r0=$GATE_FAILS
awk 'NR == FNR { n[$1]++; w[$1, n[$1]] = $2; s = $0; sub(/^[^ ]+ [^ ]+ /, "", s); t[$1, n[$1]] = s; next }
    { k = $1; i = ++m[k]; if (k in no) next
      s = $0; sub(/^[^ ]+ [^ ]+ [^ ]+ [^ ]+ /, "", s)
      if ($4 == "?") { print k ": not four bytes and a comment: " s; no[k] = 1; next }
      if (!(k in n)) { print k ": not in the table"; no[k] = 1; next }
      if (i > n[k]) { print k ": instruction " i ", `" s "`, is not in the table"; no[k] = 1; next }
      if (s != t[k, i]) { print k ": instruction " i " is `" s "`, the table has `" t[k, i] "`"; no[k] = 1; next }
      if ($4 != "-" && $4 != w[k, i]) { print k ": instruction " i ", `" s "`, is " $4 ", llvm-mc writes " w[k, i]; no[k] = 1 } }
    END { for (k in n) if (!(k in no) && m[k] < n[k]) print k ": " (m[k] + 0) " instructions, the table has " n[k] }
' "$T/tbl" "$T/src" | sort > "$T/bad"
while IFS= read -r l; do bad "bytes: $l"; done < "$T/bad"
NB=$(awk '{ print $1 }' "$T/src" | sort -u | wc -l | tr -d ' ')
NI=$(wc -l < "$T/src" | tr -d ' ')
[ "$NB" -ge 12 ] || bad "bytes: $NB riscv64 blocks read, floor 12"
[ "$GATE_FAILS" = "$r0" ] && ok "bytes: $NI instructions of $NB fns, each the table's word and text"

# ── slots ────────────────────────────────────────────────────────────────────────────────────
r0=$GATE_FAILS
awk '{ k = $1; s = $0; sub(/^[^ ]+ [^ ]+ [^ ]+ [^ ]+ /, "", s)
    if (s ~ /^param_load\(/) { n = s; sub(/^[^,]*, /, "", n); sub(/\).*/, "", n); np++; if (n + 0 >= $2) print k ": " s ", and the fn has " $2 " parameters" }
    if (s ~ /\(s0\)$/) { o = s; sub(/^.*, /, "", o); sub(/\(s0\)$/, "", o); ns++
        if ($3 != 1) print k ": `" s "`, and the fn has no `var ret`"
        else if (o + 0 != -8 * ($2 + 1)) print k ": `" s "`, and `ret` is at " (-8 * ($2 + 1)) "(s0)" } }
    END { if (np < 20 || ns < 6) print "-: " np " param_loads and " ns " stores to the frame read, floors 20 and 6" }' "$T/src" > "$T/bad"
while IFS= read -r l; do bad "slots: $l"; done < "$T/bad"
[ "$GATE_FAILS" = "$r0" ] && ok "slots: each result goes to \`ret\`, and each param_load names a parameter"

# ── table ────────────────────────────────────────────────────────────────────────────────────
if [ "$have_mc" = 0 ]; then
    echo "  SKIP: table: no llvm-mc on PATH: the table's words are not assembled again"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
elif words "$T/tbl" 3 > "$T/w" && [ "$(wc -l < "$T/w")" = "$(wc -l < "$T/tbl")" ]; then
    awk 'NR == FNR { w[NR] = $0; next } $2 != w[FNR] { k = $1; s = $0; sub(/^[^ ]+ [^ ]+ /, "", s); print k ": `" s "` is " w[FNR] ", the table has " $2 }' \
        "$T/w" "$T/tbl" > "$T/bad"
    r0=$GATE_FAILS
    while IFS= read -r l; do bad "table: $l"; done < "$T/bad"
    [ "$GATE_FAILS" = "$r0" ] && ok "table: llvm-mc gives the same $(wc -l < "$T/w" | tr -d ' ') words"
else
    bad "table: llvm-mc does not take the table's texts: $(head -1 "$T/mc.err")"
fi

if [ "$GATE_FAILS" = 0 ]; then
    if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
    echo "PASS: $G ($GATE_ROWS rows)"
    exit 0
fi
echo "FAIL: $G: $GATE_FAILS failed"
exit 1
