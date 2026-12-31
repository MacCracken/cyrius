#!/bin/sh
# dce_drops_dead_globals.sh — 6.7.21. CYRIUS_DCE=1 lays out only the globals some surviving code names: a global
# whose every use sits in a fn the dead-code pass removes takes no place in the image — no memory, and no file bytes
# for one with a value. issues/archived/2026-12-07-dce-keeps-globals-only-dead-fns-use.md
#
# THE DEFECT. FIXUP laid out every global (x86 _fx_var_layout, the aarch64 FIXUP's _gv_layout) and the writers put
# every byte of the ones with a value in the file, before and whatever the reachability pass decided, so a `var
# _ring: u8[4096];` only a dead fn wrote kept its 4 KiB of memory (the filed repro: memsz 0x002018 against
# 0x001018), and an initializer list only a dead fn read kept its file bytes too (8,616 B against 4,520 B). Now,
# after the sweep, a global that no var-address fixup outside the filled bodies names is dropped (runtime.cyr
# _dce_data_drops; util.cyr _gv_drop): the layout gives it no place, the static-init writers skip it, and every
# string and global address outside the filled bodies is patched again (x86/fixup.cyr _fx_relay, the aarch64
# FIXUP's _a64_data). The code does not move for it.
#
# ROWS (every build CYRIUS_DCE=1 unless named; sizes are the file's and the writable segment's memory)
#   G1  x86 ELF, the filed repro's two programs built as it builds them: deadbuf's file size AND its RW PT_LOAD's
#       filesz / memsz equal without's; with the flag unset deadbuf's memsz is 4 KiB more (anti-vacuous).
#   G2  x86 ELF: an initializer-list array (`var _T: i64[512] = {..}`) read only by a dead fn — file size and
#       memsz equal without's; unset, 4 KiB of file more (anti-vacuous).
#   G3  soundness, run and exit-checked: mix (a dropped table with a value and a dropped zero buffer declared
#       BEFORE the live ones, a live table, a live zero array, a live and a dropped static scalar, a string, a
#       global only top-level code reads) exits 141; dyn (a dyn formed in a live fn: its vtable stays; Tri's,
#       formed only in a dead fn, goes) exits 11.
#   G4  x86 ELF: a 200,000-byte static array inside a dead fn is dropped — file size and memsz equal the twin
#       without the fn.
#   G5  every target: --pie (CYRIUS_PIE=1) G1's sizes + mix; CYRIUS_WX=0 G2's sizes + mix; `kernel;` (data follows
#       the code, compaction moves it) a dead table makes no image larger, and the image boots under
#       qemu-system-x86_64 reading its moved live string and table; PE G1 / G2's SizeOfImage and file size + mix and
#       dyn under wine (a private prefix); aarch64 ELF (the cross compiler built from this tree) G1 / G2's sizes +
#       mix and dyn under qemu-aarch64; riscv64 ELF the same under qemu-riscv64, mix with --pie and CYRIUS_WX=0 too
#       (6.8.1); x86 Mach-O and arm64 Mach-O by header (a 64 KiB buffer and a 16 KiB table:
#       the file size and every segment's vmsize / filesize equal without's); `shared;` a dead buffer leaves the
#       .so's memsz as without it, and a dlopen host reads the live table through an export.
#   G6  with CYRIUS_DCE unset nothing drops: G1 / G2's anti-vacuous rows, and on every target the unset deadbuf
#       is larger than the unset without. (The byte-identity of every unset build against the previous compiler
#       is scripts/differential.sh's default mode, run at the release.)
#   G7  the image's caps count only the globals it keeps: two 1.5 GB arrays only a dead fn uses are refused
#       unset ("globals too large"), and with the flag build and run (exit 7) on x86 ELF, --pie, PE (wine),
#       aarch64 ELF (qemu-aarch64) and riscv64 ELF (qemu-riscv64).
#   G8  (6.8.6) a global that only something outside the program reads, a boot loader's request and a version stamp, in a
#       `kernel;` image: in the file unset, gone with the flag, and in it again when top-level code names it once, as the
#       guide says. x86 ELF32, ELF64 and --pie, aarch64, riscv64; read from the file, nothing runs.
# A runner that is absent (qemu-aarch64, qemu-riscv64, wine, qemu-system-x86_64) is a SKIP named on the last line, never a pass.
#
# MUTATION PROOF (6.7.21, each a scratch copy of src/ rebuilt with the one change, run through this gate with CYCC=
# and CYCC_AARCH64=):
#   M1 _EMIT_GVAR_STATIC_INITS / _gai_bake writing a dropped global's bytes at its stale offset -> G3 RED (mix's
#      live table reads the dropped table's values) on x86 ELF, --pie, WX=0, PE and aarch64.
#   M2 the re-patch skipped (_fx_relay / _a64_data's loop) -> G3 RED (every live global moved under its code).
#   M3 _dce_data_drops answering 0 (nothing drops, the pre-6.7.21 build) -> G1 G2 G4 G5 G7 RED.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=dce_drops_dead_globals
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
u() { od -An -t "u$2" -j "$3" -N "$2" "$1" | tr -d ' '; }   # u <file> <bytes> <offset>: one little-endian field
# elf64_rw <file>: "<p_filesz> <p_memsz>" of the first writable PT_LOAD
elf64_rw() {
    _po=$(u "$1" 8 32); _pn=$(u "$1" 2 56); _i=0
    while [ "$_i" -lt "$_pn" ]; do
        _o=$((_po + _i * 56))
        if [ "$(u "$1" 4 "$_o")" = 1 ] && [ $(( $(u "$1" 4 $((_o + 4))) & 2 )) -ne 0 ]; then
            echo "$(u "$1" 8 $((_o + 32))) $(u "$1" 8 $((_o + 40)))"; return 0
        fi
        _i=$((_i + 1))
    done
    echo "none"
}
# pe_img <file>: SizeOfImage
pe_img() { u "$1" 4 $(( $(u "$1" 4 60) + 80 )); }
# macho_segs <file>: every LC_SEGMENT_64's vmsize / filesize but __PAGEZERO's
macho_segs() {
    _n=$(u "$1" 4 16); _o=32; _i=0; _r=""
    while [ "$_i" -lt "$_n" ]; do
        if [ "$(u "$1" 4 "$_o")" = 25 ] && [ "$(u "$1" 8 $((_o + 24)))" != 0 ]; then
            _r="$_r $(u "$1" 8 $((_o + 32)))/$(u "$1" 8 $((_o + 48)))"
        fi
        _o=$((_o + $(u "$1" 4 $((_o + 4))))); _i=$((_i + 1))
    done
    echo "$_r"
}
# build <out> <src> [env assignments..] — rc in $brc; a failed build is a FAIL row by the caller
build() { _bo=$1; _bs=$2; shift 2; brc=0; env "$@" "$BCC" < "$_bs" > "$_bo" 2> "$_bo.err" || brc=$?; [ "$brc" -eq 0 ] && [ -s "$_bo" ]; }
BCC=$CC

# ── the fixtures ──────────────────────────────────────────────────────────────────────────────────────────────
# The filed repro's two programs, generated as repros/2026-12-07-dce-keeps-globals-only-dead-fns-use.sh does.
TAIL='fn main(): i64 { return 0; }
var exit_code = main(); syscall(60, exit_code);'
printf '%s\n' "$TAIL" > "$D/without.cyr"
printf 'var _ring: u8[4096];\nfn dead_ring_put(b): i64 { store8(&_ring + 7, b); return 0; }\n%s\n' "$TAIL" > "$D/deadbuf.cyr"
awk 'BEGIN { printf "var _T: i64[512] = {"; for (i = 0; i < 512; i++) printf "%s%d", (i ? ", " : ""), i * 7 + 1; print "};"
             print "fn dead_t(i): i64 { return load64(&_T + i * 8); }" }' > "$D/tbl.cyr"
printf '%s\n' "$TAIL" >> "$D/tbl.cyr"
# page-granular targets (arm64 Mach-O's 16 KiB pages): a 64 KiB buffer and a 16 KiB table
awk 'BEGIN { print "var _big: u8[65536];"; printf "var _BT: i64[2048] = {"; for (i = 0; i < 2048; i++) printf "%s%d", (i ? ", " : ""), i + 3; print "};"
             print "fn dead_big(i): i64 { store8(&_big + i, 1); return load64(&_BT + i * 8); }" }' > "$D/big.cyr"
printf '%s\n' "$TAIL" >> "$D/big.cyr"
awk 'BEGIN { printf "var _dead1: i64[512] = {"; for (i = 0; i < 512; i++) printf "%s%d", (i ? ", " : ""), i * 7 + 1; print "};" }' > "$D/mix.cyr"
cat >> "$D/mix.cyr" <<'EOF'
var _T: i64[4] = {10, 20, 30, 40};
var _dz: u8[4096];
var _z: i64[8];
var _s = 7;
var _ds = 9;
var _top_only: i64 = 4;
fn dead(i): i64 { store8(&_dz + i, 1); return load64(&_dead1 + i) + _ds; }
fn main(): i64 { store64(&_z + 8, 3); var p = "hello"; return load64(&_T + 16) + load64(&_z + 8) + _s + load8(p + 1); }
var exit_code = main() + _top_only - 4;
syscall(60, exit_code);
EOF
cat > "$D/dyn.cyr" <<'EOF'
trait Shape { fn area(self): i64; }
struct Sq { s; }
impl Shape for Sq { fn area(self): i64 { return self.s * self.s; } }
struct Tri { s; }
impl Shape for Tri { fn area(self): i64 { return self.s * 3; } }
fn area_of(o: dyn Shape): i64 { return o.area(); }
fn live_dyn(): i64 { var a = Sq { 3 }; return area_of(&a); }
fn dead_dyn(): i64 { var t = Tri { 3 }; return area_of(&t); }
syscall(60, live_dyn() + 2);
EOF
printf 'fn dead_holder(): i64 { var b[200000]; return load8(&b); }\n%s\n' "$TAIL" > "$D/stat.cyr"
printf 'var h1: u8[1500000000];\nvar h2: u8[1500000000];\nfn dead(): i64 { return load8(&h1) + load8(&h2); }\nfn main(): i64 { return 7; }\nvar exit_code = main(); syscall(60, exit_code);\n' > "$D/huge.cyr"

# sizes <label> <twin-a> <twin-b> <kind> <env..>: the two builds are equal in file size and in <kind>'s figures
sizes() {
    _l=$1; _a=$2; _b=$3; _k=$4; shift 4
    if ! build "$D/sa" "$D/$_a.cyr" "$@"; then bad "$_l: $_a did not build (rc $brc): $(head -1 "$D/sa.err")"; return 1; fi
    if ! build "$D/sb" "$D/$_b.cyr" "$@"; then bad "$_l: $_b did not build (rc $brc): $(head -1 "$D/sb.err")"; return 1; fi
    case $_k in
        elf) _fa=$(elf64_rw "$D/sa"); _fb=$(elf64_rw "$D/sb") ;;
        pe) _fa=$(pe_img "$D/sa"); _fb=$(pe_img "$D/sb") ;;
        macho) _fa=$(macho_segs "$D/sa"); _fb=$(macho_segs "$D/sb") ;;
        *) _fa=""; _fb="" ;;
    esac
    _sa=$(sz "$D/sa"); _sb=$(sz "$D/sb")
    if [ "$_sa" != "$_sb" ] || [ "$_fa" != "$_fb" ]; then
        bad "$_l: $_a is $_sa B ($_k $_fa), $_b $_sb B ($_k $_fb) — want them equal"; return 1
    fi
    ok "$_l: $_a = $_b: $_sa B, $_k $_fa"
}
# bigger <label> <twin-a> <twin-b> <kind> <env..>: with the flag unset a's figures exceed b's (anti-vacuous)
bigger() {
    _l=$1; _a=$2; _b=$3; _k=$4; shift 4
    if ! build "$D/sa" "$D/$_a.cyr" "$@" || ! build "$D/sb" "$D/$_b.cyr" "$@"; then bad "$_l: a twin did not build (rc $brc)"; return 1; fi
    case $_k in
        elf) _fa=$(elf64_rw "$D/sa" | tr ' ' '+'); _fb=$(elf64_rw "$D/sb" | tr ' ' '+') ;;
        pe) _fa=$(pe_img "$D/sa"); _fb=$(pe_img "$D/sb") ;;
        macho) _fa=$(macho_segs "$D/sa" | tr ' /' '++'); _fb=$(macho_segs "$D/sb" | tr ' /' '++') ;;
    esac
    _ta=$(( $(sz "$D/sa") + ${_fa:-0} )); _tb=$(( $(sz "$D/sb") + ${_fb:-0} ))
    if [ "$_ta" -le "$_tb" ]; then bad "$_l: unset, $_a ($_ta) is not larger than $_b ($_tb) — the fixture no longer holds the global"; return 1; fi
    ok "$_l: unset, $_a keeps its global ($_ta > $_tb)"
}
# runs <label> <fixture> <want> <how> <env..>: build with CYRIUS_DCE=1 and run it, exit-checked
QEMU=0; command -v qemu-aarch64 > /dev/null 2>&1 && QEMU=1
WINE=0; command -v wine > /dev/null 2>&1 && WINE=1
runs() {
    _l=$1; _f=$2; _w=$3; _h=$4; shift 4
    if ! build "$D/r_$_f" "$D/$_f.cyr" CYRIUS_DCE=1 "$@"; then bad "$_l: $_f did not build (rc $brc): $(grep -m1 error "$D/r_$_f.err")"; return 1; fi
    chmod +x "$D/r_$_f"; _x=0
    case $_h in
        native) cpu_run 20 60 "$D/r_$_f" > /dev/null 2>&1 || _x=$? ;;
        qemu) [ "$QEMU" = 1 ] || { SKIP="$SKIP $_l(qemu-aarch64 absent)"; return 0; }
              cpu_run 60 180 qemu-aarch64 "$D/r_$_f" > /dev/null 2>&1 || _x=$? ;;
        rv64) drv_runs main_riscv64 || { SKIP="$SKIP $_l($DRV_WHY)"; return 0; }
              cpu_run 60 180 "$(drv main_riscv64 runs)" "$D/r_$_f" > /dev/null 2>&1 || _x=$? ;;
        wine) [ "$WINE" = 1 ] || { SKIP="$SKIP $_l(wine absent)"; return 0; }
              mkdir -p "$WHM"; cp "$D/r_$_f" "$D/r_$_f.exe"
              (cd "$D" && cpu_run 120 600 env WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
                  WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' wine "./r_$_f.exe" > /dev/null 2>&1) || _x=$? ;;
    esac
    if [ "$_x" -ne "$_w" ]; then bad "$_l: the CYRIUS_DCE=1 $_f exits $_x, want $_w"; return 1; fi
    ok "$_l: $_f exits $_w"
}

# ── G1 / G2 / G4: x86 ELF ─────────────────────────────────────────────────────────────────────────────────────
sizes "G1 x86 ELF" deadbuf without elf CYRIUS_DCE=1
bigger "G6 x86 ELF" deadbuf without elf CYRIUS_X=0
sizes "G2 x86 ELF" tbl without elf CYRIUS_DCE=1
bigger "G6 x86 ELF" tbl without elf CYRIUS_X=0
sizes "G4 x86 ELF" stat without elf CYRIUS_DCE=1
bigger "G6 x86 ELF" stat without elf CYRIUS_X=0
# ── G3: soundness ─────────────────────────────────────────────────────────────────────────────────────────────
runs "G3 x86 ELF" mix 141 native CYRIUS_X=0
runs "G3 x86 ELF" dyn 11 native CYRIUS_X=0
# ── G5: every target ──────────────────────────────────────────────────────────────────────────────────────────
sizes "G5 --pie" deadbuf without elf CYRIUS_DCE=1 CYRIUS_PIE=1
runs "G5 --pie" mix 141 native CYRIUS_PIE=1
sizes "G5 CYRIUS_WX=0" tbl without elf CYRIUS_DCE=1 CYRIUS_WX=0
runs "G5 CYRIUS_WX=0" mix 141 native CYRIUS_WX=0
sizes "G5 PE" deadbuf without pe CYRIUS_DCE=1 CYRIUS_TARGET_WIN=1
sizes "G5 PE" tbl without pe CYRIUS_DCE=1 CYRIUS_TARGET_WIN=1
bigger "G6 PE" deadbuf without pe CYRIUS_TARGET_WIN=1
runs "G5 PE" mix 141 wine CYRIUS_TARGET_WIN=1
runs "G5 PE" dyn 11 wine CYRIUS_TARGET_WIN=1
sizes "G5 x86 Mach-O" big without macho CYRIUS_DCE=1 CYRIUS_MACHO=1
bigger "G6 x86 Mach-O" big without macho CYRIUS_MACHO=1
# The aarch64 compiler: CYCC_AARCH64 when given (a mutation run's), else cross-built from this tree's src.
A64=${CYCC_AARCH64:-}
if [ -z "$A64" ]; then
    arc=0; "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> "$D/cc_a64.err" || arc=$?
    if [ "$arc" -ne 0 ] || [ ! -s "$D/cc_a64" ]; then bad "G5 aarch64: cycc could not cross-build src/main_aarch64.cyr (rc $arc)"
    else chmod +x "$D/cc_a64"; A64="$D/cc_a64"; fi
fi
if [ -n "$A64" ]; then
    BCC=$A64
    sizes "G5 aarch64 ELF" deadbuf without elf CYRIUS_DCE=1
    sizes "G5 aarch64 ELF" tbl without elf CYRIUS_DCE=1
    bigger "G6 aarch64 ELF" tbl without elf CYRIUS_X=0
    runs "G5 aarch64 ELF" mix 141 qemu CYRIUS_X=0
    runs "G5 aarch64 ELF" dyn 11 qemu CYRIUS_X=0
    sizes "G5 arm64 Mach-O" big without macho CYRIUS_DCE=1 CYRIUS_MACHO_ARM=1
    bigger "G6 arm64 Mach-O" big without macho CYRIUS_MACHO_ARM=1
    BCC=$CC
fi
mkdir "$D/cc"
RV="$D/cc/main_riscv64"
drv_cc main_riscv64 "$D/cc" || { bad "G5 riscv64: $DRV_WHY"; RV=; }
if [ -n "$RV" ]; then
    BCC=$RV
    sizes "G5 riscv64 ELF" deadbuf without elf CYRIUS_DCE=1
    sizes "G5 riscv64 ELF" tbl without elf CYRIUS_DCE=1
    bigger "G6 riscv64 ELF" tbl without elf CYRIUS_X=0
    runs "G5 riscv64 ELF" mix 141 rv64 CYRIUS_X=0
    runs "G5 riscv64 --pie" mix 141 rv64 CYRIUS_PIE=1
    runs "G5 riscv64 CYRIUS_WX=0" mix 141 rv64 CYRIUS_WX=0
    runs "G5 riscv64 ELF" dyn 11 rv64 CYRIUS_X=0
    BCC=$CC
fi

# ── G5 `shared;`: an 8 KiB dead buffer gives the .so what an 8-byte one does; a dlopen host reads the live table ──
# `_unused` goes from both twins (a `shared;` object compacts since 6.8.6); only the buffer's size differs. _dead_buf
# before _tbl: the last global declared is the init's return value (the exit-value load every program's top level ends
# with), which names it.
for v in with without; do
    n=8; [ "$v" = with ] && n=8192
    {
        echo 'shared;'
        echo "var _dead_buf: u8[$n];"
        echo 'fn _unused(x): i64 { store8(&_dead_buf + x, 1); return x * 3; }'
        echo 'var _tbl: i64[4] = {10, 20, 3, 9};'
        echo 'fn exported_one(x): i64 { return load64(&_tbl + 16) + x + 34; }'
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
if ! build "$D/host" "$D/host.cyr"; then bad "G5 shared;: the dlopen host did not build (rc $brc)"
elif ! build "$D/so_w" "$D/so_with.cyr" CYRIUS_DCE=1 || ! build "$D/so_wo" "$D/so_without.cyr" CYRIUS_DCE=1; then
    bad "G5 shared;: an object did not build (rc $brc)"
else
    chmod +x "$D/host"; cp "$D/so_w" "$D/x.so"; x=0; (cd "$D" && cpu_run 20 30 ./host > /dev/null 2>&1) || x=$?
    mw=$(elf64_rw "$D/so_w"); mo=$(elf64_rw "$D/so_wo")
    if [ "$x" -ne 42 ]; then bad "G5 shared;: the host's exported_one(5) = $x, want 42 (210-213 the loader)"
    elif ! cmp -s "$D/so_w" "$D/so_wo"; then bad "G5 shared;: the .so with the 8 KiB dead buffer (RW $mw) is not the one with an 8-byte buffer (RW $mo)"
    else ok "G5 shared;: the 8 KiB dead buffer takes no memory (byte-identical to the 8-byte twin, RW $mw), the host reads the live table: 42"; fi
fi

# ── G5 `kernel;`: data follows the code; a dead table makes no image larger, and the image boots ─────────────────
# The long-mode shim and the serial / isa-debug-exit probe are dce_kernel_compaction_boots.sh's; DT, a table only
# dead_t reads (2 KiB in `with`, one word in `without`), sits between the shim's dead fns and the live G / A, so the
# drop and the compaction both move them.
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
fn dead1(x): i64 { var a = x * 4; var b = a + 7; var c = b * b; return c - a + 1007; }
EOF
        # Both twins hold dead_t, so the code before the compaction (and the 16-alignment of the data's move,
        # and a 16-aligned array's lead pad, both computed against it) is the same; only DT's size differs.
        n=1; [ "$v" = with ] && n=256
        awk -v n=$n 'BEGIN { printf "var DT: i64[%d] = {", n; for (i = 0; i < n; i++) printf "%s%d", (i ? ", " : ""), i + 100; print "};"
                             print "fn dead_t(i): i64 { return load64(&DT + i * 8); }" }'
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
    bad "G5 kernel;: an image did not build (rc $brc)"
elif ! build "$D/kw0" "$D/k_with.cyr"; then bad "G5 kernel;: the unset image did not build (rc $brc)"
else
    kw=$(sz "$D/kw"); kwo=$(sz "$D/kwo"); kw0=$(sz "$D/kw0")
    if ! cmp -s "$D/kw" "$D/kwo"; then bad "G5 kernel;: the image with the 2 KiB dead table ($kw B) is not the one with a one-word table ($kwo B)"
    elif [ "$kw0" -lt $((kw + 2048)) ]; then bad "G6 kernel;: unset, the image with the table ($kw0 B) does not hold its 2 KiB over the dropped one ($kw B)"
    else
        ok "G5 kernel;: the image with the 2 KiB dead table is byte-identical to the one-word twin ($kw B; $kw0 B unset)"
        QS=$(command -v qemu-system-x86_64 || true)
        if [ -z "$QS" ]; then SKIP="$SKIP G5-kernel-boot(qemu-system-x86_64 absent)"
        else
            QR=0
            timeout 60 "$QS" -accel tcg -kernel "$D/kw" -serial "file:$D/ks" -display none -no-reboot \
                -device isa-debug-exit,iobase=0xf4,iosize=0x04 > /dev/null 2>&1 || QR=$?
            OUT=$(od -An -tx1 -v "$D/ks" 2>/dev/null | tr -d ' \n')
            if [ "$QR" = 33 ] && [ "$OUT" = 6b646174612d6f6b20430a ]; then ok "G5 kernel;: the dropped image boots and reads its moved string and A[2]: \"kdata-ok C\""
            else bad "G5 kernel;: the CYRIUS_DCE=1 image exits QEMU $QR with serial '$OUT' (want 33 and \"kdata-ok C\\n\")"; fi
        fi
    fi
fi

# ── G7: the caps count only the kept globals ──────────────────────────────────────────────────────────────────
# cap <label> <compiler> <how> <env..>
cap() {
    _l=$1; BCC=$2; _h=$3; shift 3
    if build "$D/hu0" "$D/huge.cyr" "$@" || ! grep -q '^error: globals too large' "$D/hu0.err"; then
        bad "$_l: unset, two 1.5 GB arrays are not refused (rc $brc): $(head -1 "$D/hu0.err")"
    elif [ "$_h" = build ]; then
        if build "$D/hu1" "$D/huge.cyr" CYRIUS_DCE=1 "$@"; then ok "$_l: refused unset, built with the flag ($(sz "$D/hu1") B)"
        else bad "$_l: with the flag the image is refused (rc $brc): $(head -1 "$D/hu1.err")"; fi
    else
        runs "$_l" huge 7 "$_h" "$@" && ok "$_l: refused unset"
    fi
    BCC=$CC
}
cap "G7 x86 ELF" "$CC" native CYRIUS_X=0
cap "G7 --pie" "$CC" native CYRIUS_PIE=1
cap "G7 PE" "$CC" wine CYRIUS_TARGET_WIN=1
[ -n "$A64" ] && cap "G7 aarch64 ELF" "$A64" qemu CYRIUS_X=0
[ -n "$RV" ] && cap "G7 riscv64 ELF" "$RV" rv64 CYRIUS_X=0

# ── G8: what only something outside the program reads ───────────────────────────────────────────────────────────
# The first word of the request is the text BOOT_REQ.
printf 'kernel;\nvar req: i64[4] = {0x5145525F544F4F42, 1, 2, 3};\nvar stamp = "KERN-STAMP 1.2.3";\nvar seen = 0;\nseen = 1;\n' > "$D/out.cyr"
{ cat "$D/out.cyr"; printf 'seen = load64(&req);\nseen = load64(&stamp);\n'; } > "$D/named.cyr"
holds() { # holds <file>: which of the two the image has
    _h=""
    LC_ALL=C grep -a -q 'BOOT_REQ' "$1" && _h="req "
    LC_ALL=C grep -a -q 'KERN-STAMP' "$1" && _h="${_h}stamp"
    echo "${_h:-none}"
}
# outside <label> <compiler> <env..>
outside() {
    _l="G8 $1"; BCC=$2; shift 2
    if ! build "$D/g0" "$D/out.cyr" "$@" || ! build "$D/g1" "$D/out.cyr" CYRIUS_DCE=1 "$@" || ! build "$D/g2" "$D/named.cyr" CYRIUS_DCE=1 "$@"; then bad "$_l: an image did not build (rc $brc)"
    elif [ "$(holds "$D/g0")" != "req stamp" ]; then bad "$_l: unset, the image holds $(holds "$D/g0"), want both"
    elif [ "$(holds "$D/g1")" != none ]; then bad "$_l: with the flag the image holds $(holds "$D/g1"), and no code names it"
    elif [ "$(holds "$D/g2")" != "req stamp" ]; then bad "$_l: named once in top-level code, the image holds $(holds "$D/g2"), want both"
    else ok "$_l: the request and the stamp go with the flag, and stay when top-level code names them"; fi
    BCC=$CC
}
outside "x86 kernel;" "$CC" CYRIUS_X=0
outside "x86 ELF64 kernel;" "$CC" CYRIUS_ELF64_KERNEL=1
outside "x86 --pie kernel;" "$CC" CYRIUS_PIE=1
[ -n "$A64" ] && outside "aarch64 kernel;" "$A64" CYRIUS_X=0
[ -n "$RV" ] && outside "riscv64 kernel;" "$RV" CYRIUS_X=0

[ -n "$SKIP" ] && echo "  SKIP:$SKIP"
if [ "$FAIL" -ne 0 ]; then exit 1; fi
if [ -n "$SKIP" ]; then echo "SKIP: $G — the legs named above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G (a global only dead fns use takes no memory and no file bytes under CYRIUS_DCE=1 — x86 ELF / --pie / WX=0 / kernel; / shared; / PE / x86 Mach-O / aarch64 ELF / arm64 Mach-O / riscv64 ELF — and every live global keeps its value)"
exit 0
