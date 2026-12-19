#!/bin/sh
# compiler_reads_whole_environment.sh — 6.6.20. The compiler sees its WHOLE environment, and a
# value too long for it is refused by name, never cut.
#
# `_read_env` (src/backend/common/env.cyr) — the reader behind every CYRIUS_* knob and target
# selector on every Linux-hosted fork — made ONE 8191-byte read of /proc/self/environ. Every
# entry past that byte was invisible, and the CLI APPENDS the selectors it injects
# (CYRIUS_TARGET_WIN, CYRIUS_PIE, CYRIUS_TARGET_AGNOS, CYRIUS_DCE, CYRIUS_KERNEL*) after the
# inherited environment, so in a shell over ~8 KB (nix, CI runners, a long PATH or LS_COLORS)
# `cyrius build --win` wrote an ELF and reported OK, rc 0. An entry straddling byte 8191 was
# read SHORT: CYRIUS_KERNEL_BASE=0x40000000 linked a kernel at 0x400. And Linux and macOS cut a
# value to 255 bytes and handed it back, so a long CYRIUS_SYMS path wrote the symbol dump over
# the file named by its 255-byte prefix (Windows already refused).
#
# ⚠ 6.7.21: the shipped Linux compilers no longer read /proc here — their landing stores the entry
# stack pointer (`_args_sp0`) and `_read_env` walks the initial stack's envp (`_read_env_vec`). The
# /proc read is the FALLBACK, and the one compiler that still takes it is the seed's gen1 (cybs
# emits no landing store). The x86 rows below run on cycc (the stack walk) AND on gen1 (the /proc
# arm, built here as scripts/seed-derive-cycc.sh builds it); the read-boundary rows (past8k,
# straddle) cross a boundary only on gen1. CHANGELOG [6.7.21]
#
# Rows (every probe under `env -i`, so the layout is exact):
#   past8k   — a 9000-byte variable FIRST, then the selector: x86 (cycc, gen1) CYRIUS_TARGET_WIN=1
#              -> MZ and CYRIUS_PIE=1 -> ET_DYN; the aarch64 cross and (qemu) native compiler
#              CYRIUS_PIE=1 -> ET_DYN; cycc_cx CYRIUS_ASYNC=1 -> an async fn compiles.
#              Anti-vacuous: the same pad without the selector gives ELF / ET_EXEC / the refusal.
#   straddle — pads of 8121..8128 bytes put byte 8191 inside CYRIUS_KERNEL_BASE's value (on gen1,
#              across its second 4 KB read); the kernel's entry must still be 0x400000a8 at every
#              one, on cycc and gen1.
#   long     — (cycc, gen1) CYRIUS_SYMS of 255 bytes is honoured; of 256 bytes it is refused with a warning
#              naming CYRIUS_SYMS, writes nothing, and leaves the file at its 255-byte prefix
#              untouched.
#   once     — (6.7.20) READFILE reads CYRIUS_ALLOW_PARENT_INCLUDES / _ABSOLUTE_INCLUDES once per
#              compile: 300-byte values over 5 includes give ONE "ignoring" line each (6.7.19:
#              ten), and the program runs; `=1` read at the first include holds for the second
#              (two `..` includes, two absolute ones), with the refusal as the control.
#
# MUTATION LEDGER (6.6.20 / 6.7.21, scratch copies of src/, never the repo; cycc rebuilt from each):
#   real tree                                       -> GREEN
#   (6.6.20) _read_env's Linux arm restored to the 6.6.19 single 8191-byte read, a long value cut
#            to 255 B                               -> RED past8k x86 win + pie, straddle (8 pads), long 256
#   (6.7.21) since the stack walk took that arm's place on the shipped compilers, the same mutant
#            of the /proc arm (now gen1's alone)    -> RED past8k gen1 win + pie, straddle gen1
#                                                      (8 pads), long gen1 256; cycc's rows green
#   (6.7.21) `_read_env_vec` (the stack walk) cutting a long value to 255 B instead of refusing it
#                                                   -> RED long cycc 256, once long
#   (6.7.20) READFILE reading its switches per include again (6.7.19's compiler)
#                                                   -> RED once long (5 + 5 lines)
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: compiler_reads_whole_environment: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: compiler_reads_whole_environment: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: compiler_reads_whole_environment: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0
fail=0; rows=0; skips=0
bad() { echo "  FAIL: compiler_reads_whole_environment $1"; fail=$((fail + 1)); }
row() { rows=$((rows + 1)); }
pad() { head -c "$1" /dev/zero | tr '\0' x; }
magic() { od -An -N2 -c "$1" | tr -d ' \n'; }
etype() { od -An -j16 -N2 -tx1 "$1" | tr -d ' \n'; }   # 0200 = ET_EXEC, 0300 = ET_DYN
BIG=$(pad 9000)
# gen1, the seed's first compiler: the /proc arm's one reader since 6.7.21 (see above).
{ bootstrap/asm < bootstrap/cybs.cyr > "$T/cybs" 2>/dev/null && chmod +x "$T/cybs" \
    && "$T/cybs" < src/main.cyr > "$T/gen1" 2>/dev/null && [ -s "$T/gen1" ] && chmod +x "$T/gen1"; } \
    || { echo "FAIL: compiler_reads_whole_environment: building gen1 (seed -> cybs -> gen1) failed"; exit 1; }
X86="cycc|$CC
gen1|$T/gen1"

printf 'var x = 42;\nsyscall(60, x);\n' > "$T/p.cyr"
printf 'fn main(): i64 { return 42; }\n' > "$T/m.cyr"

# ── past8k: x86 (cycc, gen1) ────────────────────────────────────────────────────────────
# A here-document, not a pipe: `bad` / `row` count in this shell.
while IFS='|' read -r xl xc; do
    row; env -i PAD="$BIG" CYRIUS_TARGET_WIN=1 "$xc" < "$T/p.cyr" > "$T/o" 2>/dev/null
    [ "$(magic "$T/o")" = MZ ] || bad "past8k x86 $xl CYRIUS_TARGET_WIN=1 after a 9000-byte variable: magic '$(magic "$T/o")' (want MZ)"
    row; env -i PAD="$BIG" "$xc" < "$T/p.cyr" > "$T/o" 2>/dev/null
    [ "$(magic "$T/o")" = 177E ] || bad "past8k x86 $xl control: no selector gave '$(magic "$T/o")' (want an ELF)"
    row; env -i PAD="$BIG" CYRIUS_PIE=1 "$xc" < "$T/p.cyr" > "$T/o" 2>/dev/null
    [ "$(etype "$T/o")" = 0300 ] || bad "past8k x86 $xl CYRIUS_PIE=1 after a 9000-byte variable: e_type $(etype "$T/o") (want 0300, ET_DYN)"
done <<EOF
$X86
EOF

# ── past8k: aarch64 + cx ────────────────────────────────────────────────────────────────
cat src/main_aarch64.cyr | "$CC" > "$T/a64x" 2>/dev/null && chmod +x "$T/a64x" \
    || { echo "FAIL: compiler_reads_whole_environment: building the aarch64 cross failed"; exit 1; }
cat src/main_cx.cyr | "$CC" > "$T/cx" 2>/dev/null && chmod +x "$T/cx" \
    || { echo "FAIL: compiler_reads_whole_environment: building cycc_cx failed"; exit 1; }
AF="a64_cross|$T/a64x"
if command -v qemu-aarch64 >/dev/null 2>&1; then
    cat src/main_aarch64_native.cyr | "$T/a64x" > "$T/a64n" 2>/dev/null && chmod +x "$T/a64n" \
        || { echo "FAIL: compiler_reads_whole_environment: building the native aarch64 compiler failed"; exit 1; }
    AF="$AF
native_qemu|qemu-aarch64 $T/a64n"
else
    echo "  SKIP (named): native aarch64 row — qemu-aarch64 is not installed"; skips=$((skips + 1))   # 77 at the end: 6.7.22
fi
printf '%s\n' "$AF" | while IFS='|' read -r l c; do
    env -i PAD="$BIG" CYRIUS_PIE=1 $c < "$T/m.cyr" > "$T/a" 2>/dev/null
    [ "$(etype "$T/a")" = 0300 ] || { echo "  FAIL: compiler_reads_whole_environment past8k $l CYRIUS_PIE=1 after a 9000-byte variable: e_type $(etype "$T/a") (want 0300)"; echo x >> "$T/red"; }
    env -i PAD="$BIG" $c < "$T/m.cyr" > "$T/a" 2>/dev/null
    [ "$(etype "$T/a")" = 0200 ] || { echo "  FAIL: compiler_reads_whole_environment past8k $l control: e_type $(etype "$T/a") (want 0200)"; echo x >> "$T/red"; }
    echo x >> "$T/nrows"; echo x >> "$T/nrows"
done
cat > "$T/as.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/async.cyr"
async fn five(): i64 { return 5; }
fn main(): i64 { alloc_init(); var f = five(); var v = await f; return v + 30; }
syscall(60, main());
EOF
row; rc=0; env -i PAD="$BIG" CYRIUS_ASYNC=1 "$T/cx" < "$T/as.cyr" > "$T/o" 2> "$T/e" || rc=$?
[ "$rc" = 0 ] || bad "past8k cx CYRIUS_ASYNC=1 after a 9000-byte variable: rc $rc ($(grep -m1 error "$T/e"))"
row; rc=0; env -i PAD="$BIG" "$T/cx" < "$T/as.cyr" > "$T/o" 2> "$T/e" || rc=$?
{ [ "$rc" = 1 ] && grep -q 'async fn requires CYRIUS_ASYNC=1' "$T/e"; } || bad "past8k cx control: rc $rc without CYRIUS_ASYNC (want the refusal)"
[ -f "$T/nrows" ] && rows=$((rows + $(wc -l < "$T/nrows")))
[ -f "$T/red" ] && fail=$((fail + $(wc -l < "$T/red")))

# ── straddle: byte 8191 inside CYRIUS_KERNEL_BASE's value ───────────────────────────────
# Layout under env -i: "PAD=<n>\0" (n+5) "CYRIUS_KERNEL=1\0" (16) "CYRIUS_ELF64_KERNEL=1\0" (22)
# then "CYRIUS_KERNEL_BASE=" (19) — the value spans bytes n+62 .. n+71, so 8121..8128 cut it.
printf 'kernel;\nvar x = 1;\n' > "$T/k.cyr"
while IFS='|' read -r xl xc; do
    n=8121
    while [ $n -le 8128 ]; do
        row
        env -i PAD="$(pad $n)" CYRIUS_KERNEL=1 CYRIUS_ELF64_KERNEL=1 CYRIUS_KERNEL_BASE=0x40000000 "$xc" < "$T/k.cyr" > "$T/k" 2>/dev/null
        e=$(od -An -j24 -N8 -tx8 "$T/k" | tr -d ' \n')
        [ "$e" = 00000000400000a8 ] || bad "straddle $xl pad $n: kernel entry 0x$e (want 0x400000a8 — CYRIUS_KERNEL_BASE read short)"
        n=$((n + 1))
    done
done <<EOF
$X86
EOF

# ── long: a value over 255 bytes is refused by name, never cut ──────────────────────────
printf 'fn f1(): i64 { return 42; }\nvar x = f1();\nsyscall(60, x);\n' > "$T/f.cyr"
D="$T/sy"; mkdir -p "$D"
mkpath() { b="$D/"; printf '%s%s' "$b" "$(head -c $(($1 - ${#b})) /dev/zero | tr '\0' s)"; }
P255=$(mkpath 255); P256=$(mkpath 256); PRE=$(printf %s "$P256" | head -c 255)
while IFS='|' read -r xl xc; do
    rm -f "$P255" "$P256" "$PRE"
    row; env -i CYRIUS_SYMS="$P255" "$xc" < "$T/f.cyr" > "$T/o" 2>/dev/null
    grep -q ' f1$' "$P255" 2>/dev/null || bad "long $xl: a 255-byte CYRIUS_SYMS path was not honoured (no symbol dump there)"
    rm -f "$P255"; echo precious > "$PRE"
    row; rc=0; env -i CYRIUS_SYMS="$P256" "$xc" < "$T/f.cyr" > "$T/o" 2> "$T/e" || rc=$?
    [ "$rc" = 0 ] || bad "long $xl: a 256-byte CYRIUS_SYMS failed the compile (rc $rc) — refusing the knob must not fail the build"
    grep -q 'ignoring CYRIUS_SYMS: its value is longer than 255 bytes' "$T/e" || bad "long $xl: a 256-byte CYRIUS_SYMS was not refused by name on stderr"
    [ "$(cat "$PRE")" = precious ] || bad "long $xl: the 256-byte path's 255-byte prefix was overwritten (the value was cut, not refused)"
    [ ! -e "$P256" ] || bad "long $xl: something was written at the 256-byte path"
done <<EOF
$X86
EOF

# ── once: READFILE's include-policy switches are read once per compile (6.7.20) ─────────
# CYRIUS_ALLOW_PARENT_INCLUDES / CYRIUS_ALLOW_ABSOLUTE_INCLUDES were read on every include, so a
# value over 255 bytes said "ignoring ..." again for each one (10 lines for 5 includes).
O="$T/once"; mkdir -p "$O/sub"
for i in 1 2 3 4 5; do printf 'var g%d = %d;\n' $i $i > "$O/sub/i$i.cyr"; done
printf 'include "i1.cyr"\ninclude "i2.cyr"\ninclude "i3.cyr"\ninclude "i4.cyr"\ninclude "i5.cyr"\nsyscall(60, g1 + g2 + g3 + g4 + g5);\n' > "$O/sub/m.cyr"
L300=$(pad 300)
row; rc=0; (cd "$O/sub" && env -i CYRIUS_ALLOW_PARENT_INCLUDES="$L300" CYRIUS_ALLOW_ABSOLUTE_INCLUDES="$L300" "$CC" < m.cyr > "$T/o" 2> "$T/e") || rc=$?
np=$(grep -c 'ignoring CYRIUS_ALLOW_PARENT_INCLUDES: its value is longer than 255 bytes' "$T/e")
na=$(grep -c 'ignoring CYRIUS_ALLOW_ABSOLUTE_INCLUDES: its value is longer than 255 bytes' "$T/e")
[ "$rc" = 0 ] && [ "$np" = 1 ] && [ "$na" = 1 ] && [ "$(wc -l < "$T/e" | tr -d ' ')" = 2 ] \
    || bad "once long: 300-byte include switches over 5 includes: rc $rc, $np + $na 'ignoring' lines (want rc 0 and one line each)"
row; chmod +x "$T/o"; xrc=0; "$T/o" || xrc=$?
[ "$xrc" = 15 ] || bad "once long: the 5-include program exits $xrc (want 15)"
# The value read at the first include answers every later one: two `..` includes, two absolute ones.
printf 'var pa = 3;\n' > "$O/a.cyr"; printf 'var pb = 4;\n' > "$O/b.cyr"
printf 'include "../a.cyr"\ninclude "../b.cyr"\nsyscall(60, pa + pb);\n' > "$O/sub/par.cyr"
printf 'include "%s/a.cyr"\ninclude "%s/b.cyr"\nsyscall(60, pa * pb);\n' "$O" "$O" > "$O/sub/abs.cyr"
for k in par:CYRIUS_ALLOW_PARENT_INCLUDES:7 abs:CYRIUS_ALLOW_ABSOLUTE_INCLUDES:12; do
    f=${k%%:*}; r=${k#*:}; v=${r%%:*}; want=${r#*:}
    row; rc=0; (cd "$O/sub" && env -i "$v=1" "$CC" < "$f.cyr" > "$T/o" 2> "$T/e") || rc=$?
    xrc=x; [ "$rc" = 0 ] && { chmod +x "$T/o"; xrc=0; "$T/o" || xrc=$?; }
    [ "$xrc" = "$want" ] || bad "once $f: $v=1 over two includes: rc $rc, exit $xrc (want $want — the switch read at the first include must hold for the second)"
    row; rc=0; (cd "$O/sub" && env -i "$CC" < "$f.cyr" > "$T/o" 2> "$T/e") || rc=$?
    { [ "$rc" = 1 ] && grep -q "set $v=1 to permit" "$T/e"; } || bad "once $f control: without $v rc $rc (want the refusal)"
done

if [ "$fail" -ne 0 ]; then echo "FAIL compiler_reads_whole_environment: $fail of $rows row(s) red"; exit 1; fi
if [ "$skips" -gt 0 ]; then echo "SKIP: compiler_reads_whole_environment — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS compiler_reads_whole_environment: $rows rows — knobs past 8 KB honoured (x86 cycc + the seed's gen1 on the /proc fallback, aarch64 cross + native, cx), a value straddling byte 8191 read whole, a 256-byte value refused by name, READFILE's switches read once per compile"
exit 0
