#!/bin/sh
# dce_drops_dead_literals.sh — 6.7.21. CYRIUS_DCE=1 keeps only the string bytes some surviving code reads: a literal
# only dead code reads — inside a dead fn, behind a `const`, or a global's initializer whose global only dead fns read
# — is not in the image. issues/archived/2026-10-29-anuenue-dce-keeps-literals-of-dead-code.md
#
# THE DEFECT. FIXUP wrote the string pool whole, so a 100,000-byte literal only a dead fn read stayed (the filed
# repro: 104,528 B against 4,520 B), and every consumer of agnostik carried bayan's 307 KB of Unicode tables. Now,
# after the sweep, a string fixup counts when its site survives (runtime.cyr _dce_str_compact) — except a global's
# lone-literal initializer (`var _P = "..";`, recorded by parse/decl/gvar_init.cyr _gvp_close) whose global no
# surviving code outside such an initializer names. From each counted offset the bytes to the next NUL are kept, and a
# NUL-holding literal's whole window (lex/string.cyr _lex_lit_done records it: interning can alias such a literal
# across segments, 6.6.15). The pool is compacted in place and every string fixup rewritten before the data is
# patched again (x86/fixup.cyr _fx_relay, the aarch64 FIXUP's _a64_data). Equal bytes are one copy, kept while ANY
# reader of any declaration of them survives, and stay pointer-equal.
#
# ROWS (every build CYRIUS_DCE=1 unless named)
#   L1  x86 ELF, the filed repro's three programs generated as it generates them: global and fnlocal come to
#       without's size and hold no copy of the literal; unset both hold it (anti-vacuous).
#   L2  the bayan shape: two 20 / 30 KB global pieces and a 40 KB const, read only by dead fns — the image is
#       without's size, and byte-identical to the twin whose dead literals are one byte each (every target: the
#       code and the data around the dropped bytes are exactly the twin's, so a stale address anywhere differs);
#       unset the image is 90 KB larger (anti-vacuous).
#   L3  shared bytes (`sound`, exit 42): the same 20,000 bytes read by a dead fn through one global and by live code
#       through another stay ONE copy and read right; a dead fn's and a dead const's literals are gone, a live
#       initializer's and a live const's read right.
#   L4  a NUL-holding literal aliased across segments (`nul`, exit 43): the 6.6.15 shape `"a"` (dead), `"a\0a"`,
#       `"zzzz"`, and `"m"`, `"n"` (dead) under `"m\0n"` (interned onto their two segments) read right.
#   L5  equal literals compare pointer-equal after the compaction (`sound`: a global's and a fn's "same-bytes").
#   L6  every target: --pie, CYRIUS_WX=0 and CYRIUS_RELEASE=1 (sound + nul run, L2 twins); PE (L2 twins, sound + nul
#       under wine in a private prefix, and tests/tcyr/crossos/pe_import_dll_honoured.tcyr — its `#pe_import` DLL
#       names are read through pointers into the pool); x86 Mach-O and arm64 Mach-O (L2 twins byte-identical: arm64
#       Mach-O's __got and __DATA move down with the strings); aarch64 ELF (L2 twins, sound + nul under
#       qemu-aarch64); riscv64 ELF (6.8.1: the same as built, with --pie and with CYRIUS_WX=0, under qemu-riscv64);
#       `kernel;` (twins byte-identical, the image boots under qemu-system-x86_64 and prints its live
#       string); `shared;` (twins byte-identical, a dlopen host reads a live literal through an export: 42).
# A runner that is absent (qemu-aarch64, qemu-riscv64, wine, qemu-system-x86_64) is a SKIP named on the last line, never a pass.
#
# MUTATION PROOF (6.7.21, each a scratch copy of src/ rebuilt with the one change, run through this gate with CYCC=
# and CYCC_AARCH64=):
#   L7a the bytes kept by segment only (_dce_sx_bytes ignoring the recorded extents) -> L4 RED (nul exits 50) on
#       x86 ELF, --pie, WX=0, CYRIUS_RELEASE=1, PE and aarch64.
#   L7b each declaration judged by its own readers (a non-counting initializer clearing its offset) -> L3 RED (sound
#       exits 100) on every target.
#   L7c the initializer attribution off (_gvp_close records nothing) -> L1 global and L2 RED.
#   L7d the arm64 Mach-O __got re-patch skipped -> the arm64 Mach-O L2 twins differ.
#   L7e the `#pe_import` names left in the pool (_pe_udll_own a no-op) -> pe_import_dll_honoured RED under wine.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=dce_drops_dead_literals
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit (gate.inc's _wine_down).
WP="$D/wine"
WHM="$D/whome"
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
trap '_wine_down "$WP"; rm -rf "$D"' EXIT
ulimit -c 0 2>/dev/null || true
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_DCE CYRIUS_DCE_VERBOSE CYRIUS_COVERAGE CYRIUS_PIE CYRIUS_WX CYRIUS_RELEASE CYRIUS_ASYNC
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM
cd "$ROOT" || exit 1
FAIL=0
SKIP=""
ok()  { echo "  ok [$1]"; }
bad() { echo "FAIL: $G [$1]"; FAIL=1; }
cpu_run() { _cs=$1; _ws=$2; shift 2; (ulimit -S -t "$_cs" 2>/dev/null; exec timeout "$_ws" "$@"); }
sz() { wc -c < "$1" | tr -d ' '; }
# copies <file> <marker>: how many lines of the image hold the marker (the repro's own count)
copies() { LC_ALL=C grep -a -c "$2" "$1" || true; }
# build <out> <src> [env assignments..] — rc in $brc; a failed build is a FAIL row by the caller
build() { _bo=$1; _bs=$2; shift 2; brc=0; env "$@" "$BCC" < "$_bs" > "$_bo" 2> "$_bo.err" || brc=$?; [ "$brc" -eq 0 ] && [ -s "$_bo" ]; }
BCC=$CC

# ── the fixtures ──────────────────────────────────────────────────────────────────────────────────────────────
# L1: the filed repro's three programs, generated as repros/2026-10-29-dce-keeps-literals-of-dead-code.sh does.
BIG=$(head -c 100000 /dev/zero | tr '\0' 'q')
TAIL='fn main() { return 0; }
var exit_code = main(); syscall(60, exit_code);'
printf '%s\n' "$TAIL" > "$D/without.cyr"
printf 'var _BIG = "%s";\nfn unused() { return load8(_BIG); }\n%s\n' "$BIG" "$TAIL" > "$D/global.cyr"
printf 'fn unused() { var b = "%s"; return load8(b); }\n%s\n' "$BIG" "$TAIL" > "$D/fnlocal.cyr"
# L2: the bayan shape (lib/unicode's `var _UNICODE_*_PIECE_N = "..";` tables, read through if-chains by fns nothing
# calls), and its twin with one-byte pieces. A live global, a live zero buffer and a live string sit after them, so a
# stale address in either twin reads wrong (and the twins differ).
bay() {
    printf 'var _P0 = "%s";\nvar _P1 = "%s";\nconst _K = "%s";\n' "$1" "$2" "$3"
    cat <<'EOF'
fn _cat_lookup(i): i64 {
    if (i < 20000) { return load8(_P0 + i); }
    if (i < 50000) { return load8(_P1 + i - 20000); }
    return load8(_K + i - 50000);
}
fn unicode_category(cp): i64 { return _cat_lookup(cp); }
var _T: i64[4] = {10, 20, 30, 40};
var _z: i64[8];
fn main(): i64 { store64(&_z + 8, 3); var p = "hello"; return load64(&_T + 16) + load64(&_z + 8) + load8(p + 1) - 92; }
var exit_code = main(); syscall(60, exit_code);
EOF
}
bay "$(head -c 20000 /dev/zero | tr '\0' 'a')" "$(head -c 30000 /dev/zero | tr '\0' 'b')" \
    "$(head -c 40000 /dev/zero | tr '\0' 'c')" > "$D/bay.cyr"
bay a b c > "$D/bay1.cyr"
printf 'var _T: i64[4] = {10, 20, 30, 40};\nvar _z: i64[8];\n' > "$D/baynone.cyr"
printf 'fn main(): i64 { store64(&_z + 8, 3); var p = "hello"; return load64(&_T + 16) + load64(&_z + 8) + load8(p + 1) - 92; }\n' >> "$D/baynone.cyr"
printf 'var exit_code = main(); syscall(60, exit_code);\n' >> "$D/baynone.cyr"
# L3 / L5: shared bytes, initializers and consts, pointer identity.
A20=$(head -c 20000 /dev/zero | tr '\0' 'a')
cat > "$D/sound.cyr" <<EOF
var _P0 = "$A20";
var _Q0 = "$A20";
var _D1 = "dead-only-initializer";
var _L1 = "live-initializer";
const _KC = "const-live";
const _KD = "const-dead-xyz";
var _G = "same-bytes";
fn dead_p(i): i64 { var w = "dead-fn-local-xyz"; return load8(_P0 + i) + load8(_D1) + load8(_KD) + load8(w); }
fn same(): i64 { return "same-bytes"; }
fn main(): i64 {
    var i = 0;
    while (i < 20000) { if (load8(_Q0 + i) != 97) { return 100; } i = i + 1; }
    if (load8(_Q0 + 20000) != 0) { return 101; }
    if (_G != same()) { return 103; }
    if (load8(_L1 + 5) != 105) { return 104; }
    if (load8(_KC + 6) != 108) { return 105; }
    var h = "hello";
    if (load8(h + 4) != 111) { return 106; }
    return 42;
}
var exit_code = main(); syscall(60, exit_code);
EOF
# L4: the literals in this order make "a\0a" its own two segments after "a", and "m\0n" interned ONTO "m" and "n".
cat > "$D/nul.cyr" <<'EOF'
fn dead_a(): i64 { var a = "a"; return load8(a); }
fn live_ana(): i64 { var b = "a\0a"; return load8(b) + load8(b + 2) * 7; }
fn live_z(): i64 { var z = "zzzz"; return load8(z + 3); }
fn dead_mn(): i64 { var m = "m"; var n = "n"; return load8(m) + load8(n); }
fn live_mn(): i64 { var x = "m\0n"; return load8(x) + load8(x + 2) * 3; }
fn live_q(): i64 { var y = "qq"; return load8(y + 1); }
fn main(): i64 {
    if (live_ana() != 97 + 97 * 7) { return 50; }
    if (live_z() != 122) { return 51; }
    if (live_mn() != 109 + 110 * 3) { return 52; }
    if (live_q() != 113) { return 53; }
    return 43;
}
var exit_code = main(); syscall(60, exit_code);
EOF

# twins <label> <env..>: bay and bay1 build byte-identical with the flag; bay is baynone's size
twins() {
    _l=$1; shift
    if ! build "$D/t_big" "$D/bay.cyr" CYRIUS_DCE=1 "$@"; then bad "$_l: bay did not build (rc $brc): $(head -1 "$D/t_big.err")"; return 1; fi
    if ! build "$D/t_one" "$D/bay1.cyr" CYRIUS_DCE=1 "$@"; then bad "$_l: bay1 did not build (rc $brc)"; return 1; fi
    if ! build "$D/t_big0" "$D/bay.cyr" "$@"; then bad "$_l: bay did not build unset (rc $brc)"; return 1; fi
    _b=$(sz "$D/t_big"); _b0=$(sz "$D/t_big0")
    if ! cmp -s "$D/t_big" "$D/t_one"; then bad "$_l: bay ($_b B) is not byte-identical to its one-byte twin ($(sz "$D/t_one") B)"; return 1; fi
    if [ "$_b0" -lt $((_b + 40000)) ]; then bad "$_l: unset, bay ($_b0 B) does not hold its 90 KB of literals over the flag's ($_b B)"; return 1; fi
    ok "$_l: bay = its one-byte twin, $_b B ($_b0 B unset)"
}
# runs <label> <fixture> <want> <how> <env..>: build with CYRIUS_DCE=1 and run it, exit-checked
QEMU=0; command -v qemu-aarch64 > /dev/null 2>&1 && QEMU=1
WINE=0; command -v wine > /dev/null 2>&1 && WINE=1
runs() {
    _l=$1; _f=$2; _w=$3; _h=$4; shift 4
    _src="$D/$_f.cyr"; [ -f "$_src" ] || _src=$_f
    _o="$D/r_$(basename "$_f" | tr '.' '_')"
    if ! build "$_o" "$_src" CYRIUS_DCE=1 "$@"; then bad "$_l: $_f did not build (rc $brc): $(grep -m1 error "$_o.err")"; return 1; fi
    chmod +x "$_o"; _x=0
    case $_h in
        native) cpu_run 20 60 "$_o" > /dev/null 2>&1 || _x=$? ;;
        qemu) [ "$QEMU" = 1 ] || { SKIP="$SKIP $_l(qemu-aarch64 absent)"; return 0; }
              cpu_run 60 180 qemu-aarch64 "$_o" > /dev/null 2>&1 || _x=$? ;;
        rv64) drv_runs main_riscv64 || { SKIP="$SKIP $_l($DRV_WHY)"; return 0; }
              cpu_run 60 180 "$(drv main_riscv64 runs)" "$_o" > /dev/null 2>&1 || _x=$? ;;
        wine) [ "$WINE" = 1 ] || { SKIP="$SKIP $_l(wine absent)"; return 0; }
              mkdir -p "$WHM"; cp "$_o" "$_o.exe"
              (cd "$D" && cpu_run 120 600 env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                  WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' wine "$_o.exe" > "$_o.out" 2>&1) || _x=$? ;;
    esac
    if [ "$_x" -ne "$_w" ]; then bad "$_l: the CYRIUS_DCE=1 $_f exits $_x, want $_w"; return 1; fi
    ok "$_l: $_f exits $_w"
}

# ── L1: the filed repro ───────────────────────────────────────────────────────────────────────────────────────
if ! build "$D/without" "$D/without.cyr" CYRIUS_DCE=1; then bad "L1: without did not build (rc $brc)"
else
    w=$(sz "$D/without")
    for p in global fnlocal; do
        if ! build "$D/$p" "$D/$p.cyr" CYRIUS_DCE=1; then bad "L1: $p did not build (rc $brc): $(head -1 "$D/$p.err")"; continue; fi
        n=$(copies "$D/$p" qqqqqqqqqqqqqqqqqqqq); s=$(sz "$D/$p")
        if [ "$s" != "$w" ] || [ "$n" != 0 ]; then bad "L1: $p is $s B with $n copies of the literal (want without's $w B, 0)"
        else ok "L1: $p $s B = without, literal in image: 0"; fi
        if ! build "$D/${p}0" "$D/$p.cyr"; then bad "L1: $p did not build unset (rc $brc)"
        elif [ "$(copies "$D/${p}0" qqqqqqqqqqqqqqqqqqqq)" = 0 ]; then bad "L1: unset, $p holds no copy of the literal — the fixture no longer holds it"
        else ok "L1: unset, $p keeps the literal ($(sz "$D/${p}0") B)"; fi
    done
fi

# ── L2 / L3 / L4 / L5: x86 ELF ────────────────────────────────────────────────────────────────────────────────
if build "$D/bn" "$D/baynone.cyr" CYRIUS_DCE=1 && build "$D/bb" "$D/bay.cyr" CYRIUS_DCE=1; then
    if [ "$(sz "$D/bb")" != "$(sz "$D/bn")" ]; then bad "L2 x86 ELF: bay is $(sz "$D/bb") B, the program without the tables $(sz "$D/bn") B"
    else ok "L2 x86 ELF: bay $(sz "$D/bb") B = the program without the tables"; fi
else bad "L2 x86 ELF: a probe did not build (rc $brc)"; fi
twins "L2 x86 ELF"
runs "L2 x86 ELF" bay 42 native
runs "L3/L5 x86 ELF" sound 42 native
if [ -s "$D/r_sound" ]; then
    m=0; for k in dead-only-initializer const-dead-xyz dead-fn-local-xyz; do [ "$(copies "$D/r_sound" "$k")" = 0 ] || m="$m $k"; done
    if [ "$m" != 0 ]; then bad "L3 x86 ELF: sound still holds the dead literal(s)${m#0}"
    elif [ "$(LC_ALL=C grep -a -o 'aaaaaaaaaa' "$D/r_sound" | wc -l)" -gt 2100 ]; then bad "L3 x86 ELF: sound holds the 20,000 shared bytes twice"
    else ok "L3 x86 ELF: sound holds no dead literal and one copy of the shared bytes"; fi
fi
runs "L4 x86 ELF" nul 43 native
# ── L6: every target ──────────────────────────────────────────────────────────────────────────────────────────
for v in "--pie:CYRIUS_PIE=1" "CYRIUS_WX=0:CYRIUS_WX=0" "CYRIUS_RELEASE=1:CYRIUS_RELEASE=1"; do
    l=${v%%:*}; e=${v#*:}
    twins "L6 $l" "$e"
    runs "L6 $l" sound 42 native "$e"
    runs "L6 $l" nul 43 native "$e"
done
twins "L6 PE" CYRIUS_TARGET_WIN=1
runs "L6 PE" sound 42 wine CYRIUS_TARGET_WIN=1
runs "L6 PE" nul 43 wine CYRIUS_TARGET_WIN=1
runs "L6 PE #pe_import" tests/tcyr/crossos/pe_import_dll_honoured.tcyr 0 wine CYRIUS_TARGET_WIN=1
twins "L6 x86 Mach-O" CYRIUS_MACHO=1
# The aarch64 compiler: CYCC_AARCH64 when given (a mutation run's), else cross-built from this tree's src.
A64=${CYCC_AARCH64:-}
if [ -z "$A64" ]; then
    arc=0; "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> "$D/cc_a64.err" || arc=$?
    if [ "$arc" -ne 0 ] || [ ! -s "$D/cc_a64" ]; then bad "L6 aarch64: cycc could not cross-build src/main_aarch64.cyr (rc $arc)"
    else chmod +x "$D/cc_a64"; A64="$D/cc_a64"; fi
fi
if [ -n "$A64" ]; then
    BCC=$A64
    twins "L6 aarch64 ELF"
    runs "L6 aarch64 ELF" sound 42 qemu
    runs "L6 aarch64 ELF" nul 43 qemu
    twins "L6 arm64 Mach-O" CYRIUS_MACHO_ARM=1
    BCC=$CC
fi
mkdir "$D/cc"
if drv_cc main_riscv64 "$D/cc"; then
    BCC="$D/cc/main_riscv64"
    for v in "ELF:CYRIUS_X=0" "--pie:CYRIUS_PIE=1" "CYRIUS_WX=0:CYRIUS_WX=0"; do
        l=${v%%:*}; e=${v#*:}
        twins "L6 riscv64 $l" "$e"
        runs "L6 riscv64 $l" sound 42 rv64 "$e"
        runs "L6 riscv64 $l" nul 43 rv64 "$e"
    done
    BCC=$CC
else bad "L6 riscv64: $DRV_WHY"; fi

# ── L6 `shared;`: a dead literal leaves the .so byte-identical to its one-byte twin; a dlopen host reads a live one ─
# _dead_lit before _tail: the last global declared is the init's return value (the exit-value load every program's top
# level ends with), which names it — a read that runs, so its literal stays. Not a constant scalar (`var _tail = 3;`):
# that one is baked into the image, and the load skips it.
for v in with without; do
    lit=x; [ "$v" = with ] && lit=$(head -c 8192 /dev/zero | tr '\0' 'w')
    {
        echo 'shared;'
        echo "var _dead_lit = \"$lit\";"
        echo 'var _tail = "t";'
        echo 'fn _unused(x): i64 { return load8(_dead_lit + x); }'
        echo 'fn exported_one(x): i64 { var s = "live-literal"; return load8(s + 5) - 108 + x + 37; }'
    } > "$D/so_$v.cyr"
done
cat > "$D/host.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/mmap.cyr"
include "lib/dynlib.cyr"
include "lib/fnptr.cyr"
fn host_run(): i64 {
    alloc_init();
    if (dynlib_bootstrap_cpu_features() != 0) { return 210; }
    var h = dynlib_open("./x.so");
    if (h == 0) { return 211; }
    if (dynlib_init(h) != 0) { return 212; }
    var f1 = dynlib_sym(h, "exported_one");
    if (f1 == 0) { return 213; }
    return fncall1(f1, 5);
}
syscall(60, host_run());
EOF
if ! build "$D/host" "$D/host.cyr"; then bad "L6 shared;: the dlopen host did not build (rc $brc)"
elif ! build "$D/so_w" "$D/so_with.cyr" CYRIUS_DCE=1 || ! build "$D/so_wo" "$D/so_without.cyr" CYRIUS_DCE=1; then
    bad "L6 shared;: an object did not build (rc $brc)"
elif ! build "$D/so_w0" "$D/so_with.cyr"; then bad "L6 shared;: the unset object did not build (rc $brc)"
else
    chmod +x "$D/host"; cp "$D/so_w" "$D/x.so"; x=0; (cd "$D" && cpu_run 20 30 ./host > /dev/null 2>&1) || x=$?
    if [ "$x" -ne 42 ]; then bad "L6 shared;: the host's exported_one(5) = $x, want 42 (210-213 the loader)"
    elif ! cmp -s "$D/so_w" "$D/so_wo"; then bad "L6 shared;: the .so with the 8 KiB dead literal ($(sz "$D/so_w") B) is not the one-byte twin ($(sz "$D/so_wo") B)"
    elif [ "$(sz "$D/so_w0")" -lt $(( $(sz "$D/so_w") + 8000 )) ]; then bad "L6 shared;: unset, the .so ($(sz "$D/so_w0") B) does not hold the 8 KiB literal"
    else ok "L6 shared;: the 8 KiB dead literal is gone (byte-identical to the one-byte twin, $(sz "$D/so_w") B), the host reads a live one: 42"; fi
fi

# ── L6 `kernel;`: data follows the code; a dead literal makes no image larger, and the image boots ──────────────
# The long-mode shim and the serial / isa-debug-exit probe are dce_kernel_compaction_boots.sh's (dce_drops_dead_globals'
# kernel row); _DL, a literal only dead_t reads (4 KiB in `with`, one byte in `without`), sits before the live string.
for v in with without; do
    {
        cat <<'EOF'
kernel;
asm {
    0xFA;
    0xBC; 0x00; 0x00; 0x09; 0x00;
    0xBF; 0x00; 0x00; 0x07; 0x00;
    0xB9; 0x00; 0x10; 0x00; 0x00;
    0x31; 0xC0;
    0xFC;
    0xF3; 0xAB;
    0xC7; 0x05; 0x00; 0x00; 0x07; 0x00; 0x03; 0x10; 0x07; 0x00;
    0xC7; 0x05; 0x00; 0x10; 0x07; 0x00; 0x03; 0x20; 0x07; 0x00;
    0xC7; 0x05; 0x00; 0x20; 0x07; 0x00; 0x83; 0x00; 0x00; 0x00;
    0xC7; 0x05; 0x08; 0x20; 0x07; 0x00; 0x83; 0x00; 0x20; 0x00;
    0xC7; 0x05; 0x0C; 0x30; 0x07; 0x00; 0x00; 0x9A; 0x20; 0x00;
    0xC7; 0x05; 0x14; 0x30; 0x07; 0x00; 0x00; 0x92; 0x00; 0x00;
    0x66; 0xC7; 0x05; 0x00; 0x31; 0x07; 0x00; 0x17; 0x00;
    0xC7; 0x05; 0x02; 0x31; 0x07; 0x00; 0x00; 0x30; 0x07; 0x00;
    0x0F; 0x01; 0x15; 0x00; 0x31; 0x07; 0x00;
    0xB8; 0x00; 0x00; 0x07; 0x00;
    0x0F; 0x22; 0xD8;
    0x0F; 0x20; 0xE0;
    0x83; 0xC8; 0x20;
    0x0F; 0x22; 0xE0;
    0xB9; 0x80; 0x00; 0x00; 0xC0;
    0x0F; 0x32;
    0x0D; 0x00; 0x01; 0x00; 0x00;
    0x0F; 0x30;
    0x0F; 0x20; 0xC0;
    0x0D; 0x01; 0x00; 0x00; 0x80;
    0x0F; 0x22; 0xC0;
    0xE8; 0x00; 0x00; 0x00; 0x00;
    0x5B;
    0x83; 0xC3; 0x08;
    0x6A; 0x08;
    0x53;
    0xCB;
    0x48; 0xBC; 0x00; 0x00; 0x09; 0x00; 0x00; 0x00; 0x00; 0x00;
    0x48; 0x89; 0xE5;
}
fn dead0(x): i64 { var a = x * 3; var b = a + 7; var c = b * b; return c - a + 7; }
EOF
        lit=y; [ "$v" = with ] && lit=$(head -c 4096 /dev/zero | tr '\0' 'k')
        printf 'fn dead_t(i): i64 { var dl = "%s"; return load8(dl + i); }\n' "$lit"
        cat <<'EOF'
var G = 40;
var A: i64[4] = {65, 66, 67, 68};
fn putc(c): i64 {
    asm { 0x89; 0xF8; 0xBA; 0xF8; 0x03; 0x00; 0x00; 0xEE; }
    return 0;
}
fn main(): i64 {
    var s = "kdata-ok ";
    var i = 0;
    while (i < 9) { putc(load8(s + i)); i = i + 1; }
    putc(A[2] + G - 40);
    putc(10);
    return 0;
}
main();
asm {
    0xB0; 0x10;
    0xE6; 0xF4;
    0xFA; 0xF4; 0xEB; 0xFE;
}
EOF
    } > "$D/k_$v.cyr"
done
if ! build "$D/kw" "$D/k_with.cyr" CYRIUS_DCE=1 || ! build "$D/kwo" "$D/k_without.cyr" CYRIUS_DCE=1; then
    bad "L6 kernel;: an image did not build (rc $brc)"
elif ! build "$D/kw0" "$D/k_with.cyr"; then bad "L6 kernel;: the unset image did not build (rc $brc)"
else
    kw=$(sz "$D/kw"); kwo=$(sz "$D/kwo"); kw0=$(sz "$D/kw0")
    if ! cmp -s "$D/kw" "$D/kwo"; then bad "L6 kernel;: the image with the 4 KiB dead literal ($kw B) is not the one-byte twin ($kwo B)"
    elif [ "$kw0" -lt $((kw + 4096)) ]; then bad "L6 kernel;: unset, the image ($kw0 B) does not hold the 4 KiB literal over the flag's ($kw B)"
    else
        ok "L6 kernel;: the image with the 4 KiB dead literal is byte-identical to the one-byte twin ($kw B; $kw0 B unset)"
        QS=$(command -v qemu-system-x86_64 || true)
        if [ -z "$QS" ]; then SKIP="$SKIP L6-kernel-boot(qemu-system-x86_64 absent)"
        else
            QR=0
            timeout 60 "$QS" -accel tcg -kernel "$D/kw" -serial "file:$D/ks" -display none -no-reboot \
                -device isa-debug-exit,iobase=0xf4,iosize=0x04 > /dev/null 2>&1 || QR=$?
            OUT=$(od -An -tx1 -v "$D/ks" 2>/dev/null | tr -d ' \n')
            if [ "$QR" = 33 ] && [ "$OUT" = 6b646174612d6f6b20430a ]; then ok "L6 kernel;: the image boots and reads its moved live string and A[2]: \"kdata-ok C\""
            else bad "L6 kernel;: the CYRIUS_DCE=1 image exits QEMU $QR with serial '$OUT' (want 33 and \"kdata-ok C\\n\")"; fi
        fi
    fi
fi

[ -n "$SKIP" ] && echo "  SKIP:$SKIP"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
if [ -n "$SKIP" ]; then echo "SKIP: $G — the legs named above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G (a literal only dead code reads is not in the image under CYRIUS_DCE=1 — x86 ELF / --pie / WX=0 / CYRIUS_RELEASE=1 / kernel; / shared; / PE / x86 Mach-O / aarch64 ELF / arm64 Mach-O / riscv64 ELF — and every live literal reads right, equal ones one copy)"
exit 0
