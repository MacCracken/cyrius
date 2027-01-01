#!/bin/sh
# tests/gates/memory/blocks_of_their_own.sh — 6.8.9
#
# A BUFFER OF THE COMPILER'S THAT HAS ITS OWN MAPPING (util.cyr `_mem_block`) IS AS LARGE AS ITS USER SAYS, AND NOBODY
# READS OR WRITES PAST IT. Through 6.8.8 a compile of one line asked for 1,810 MiB: 1 GiB for the file it would write,
# before it had read a byte. Windows counts that as used, and a board with less memory and swap than that refuses it.
# Now the file's buffer is mapped when its writer knows the size, so a writer that names a size too small, or that takes
# the address before it has named one, writes where nothing is: EMITELF_SHARED and EMITELF_OBJ took the address first,
# the FAE writer put its debug part behind the size that it named, and two writers pad behind theirs (the 32-bit kernel,
# Intel macOS).
#
# The judge is a compiler built here from a copy of src/ in which a block ends at a page that is not there, and in which
# an outgrown block is gone. A byte too far ends it with a signal.
#
#   W <writer>   each writer of a file, with 8 lengths of one string so that every pad has its turn: the same bytes as
#                the real compiler
#   J            JavaScript, whose buffer doubles as the text grows
#   M <driver>   a program of one line compiles in 560,000 KiB of address space (1,610,000 through 6.8.8)
#   R            a file that the system has no room for is refused by name, and nothing is written
#
# mutant: kernel32_pad src/backend/x86/fixup.cyr EMITELF_KERNEL "(shdr_off + shnum * shentsize + 7) & (0 - 8)" => "shdr_off + shnum * shentsize" -> "W kernel, 32 bits"
# mutant: macos_page src/backend/macho/emit_x86.cyr EMITMACHO_EXEC "_output_open(S, seg_filepg, _gv_isz)" => "_output_open(S, seg_filesz, _gv_isz)" -> "W Intel macOS"
# mutant: dust_not_counted src/backend/fae/emit.cyr EMITFAE "        end = dat + du;\n" => "" -> "W agnos, FAE"
# mutant: shared_symbols src/backend/x86/fixup.cyr EMITELF_SHARED "_output_open(S, filesz, _gv_isz)" => "_output_open(S, dynsym_off, _gv_isz)" -> "W shared object"
# mutant: a_gib_again src/backend/common/runtime.cyr _output_open "_mem_block(filesz, " => "_mem_block(_output_cap, " -> "M main"
# mutant: js_moves src/backend/js/emit.cyr _js_grow "    _js_buf = p;\n" => "    if (_js_buf == 0) { _js_buf = p; }\n" -> "J"
# CHANGELOG [6.8.9]
set -u
G=blocks_of_their_own
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE CYRIUS_RELEASE CYRIUS_WX CYRIUS_DUST
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0

# the compilers: the real ones in $T/r, and in $T/g those whose blocks end at a missing page
mkdir -p "$T/r" "$T/g" "$T/t"
cp -r src "$T/t/src"; ln -s "$ROOT/lib" "$T/t/lib"
U="$T/t/src/common/util.cyr"
a=$(grep -c '^    return p + 4096;$' "$U"); b=$(grep -c '^    if (p != 0) { _mem_unmap(p - 4096, n + 8192); }$' "$U")
[ "$a$b" = 11 ] || { echo "FAIL: $G: util.cyr's _mem_block and _mem_drop are not as this gate knows them ($a, $b lines)"; exit 1; }
sed -i -e 's/^    return p + 4096;$/    var r = p + 4096 + ((n + 4095) \& (0 - 4096)); _mem_unmap(r, 4096); _mem_unmap(p, 4096); return r - n;/' \
    -e 's/^    if (p != 0) { _mem_unmap(p - 4096, n + 8192); }$/    if (p != 0) { _mem_unmap(p \& (0 - 4096), n); }/' "$U"
for d in $(drivers here=direct); do
    drv_cc "$d" "$T/r" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    ( cd "$T/t" && "$CC" < "src/$d.cyr" > "$T/g/$d" 2> "$T/err" ) && [ -s "$T/g/$d" ] || { echo "FAIL: $G: src/$d.cyr with the missing pages does not build: $(grep -a -m1 error "$T/err")"; exit 1; }
    chmod +x "$T/g/$d"
done

# src <mode line or nothing> <n>: a program with each kind of global, n letters in its string
src() {
    s=""; i=0; while [ "$i" -lt "$2" ]; do s="${s}x"; i=$((i + 1)); done
    printf '%s\nvar a = 5;\nvar b: i64[700];\nvar c: i64[3] = {1, 2, 3};\nvar w: u8 = 7;\nfn f(x): i64 { b[1] = x; return b[1] + a + w; }\nvar s = "text %s";\nvar q = f(load8(s));\n' "$1" "$s"
}
# w <row> <driver> <mode line or -> [<variable>=<value>]...
w() {
    row=$1; d=$2; m=$3; shift 3
    [ "$m" != - ] || m=""
    k=0; why=""
    while [ "$k" -lt 8 ]; do
        src "$m" "$k" > "$T/p.cyr"
        x=0; env "$@" "$T/r/$d" < "$T/p.cyr" > "$T/o" 2> "$T/e" || x=$?
        y=0; env "$@" "$T/g/$d" < "$T/p.cyr" > "$T/o2" 2> "$T/e2" || y=$?
        if [ "$x" != 0 ] || [ ! -s "$T/o" ]; then why="the compiler's rc is $x: $(grep -a -m1 error "$T/e")"; break; fi
        if [ "$y" != 0 ] || ! cmp -s "$T/o" "$T/o2"; then why="with $k letters rc $y, $(wc -c < "$T/o2") bytes for $(wc -c < "$T/o")"; break; fi
        k=$((k + 1))
    done
    if [ -z "$why" ]; then ok "W $row"; else bad "W $row: $why"; fi
}
E1=CYRIUS_LIB_OVERLAY=
w "Linux" main - $E1
w "Linux, code and data in one segment" main - CYRIUS_WX=0
w "Linux, --pie" main - CYRIUS_PIE=1
w "Linux, without dead code" main - CYRIUS_DCE=1
w "shared object" main "shared;" $E1
w "object" main "object;" $E1
w "kernel, 32 bits" main "kernel;" $E1
w "kernel, 64 bits" main "kernel;" CYRIUS_ELF64_KERNEL=1
w "kernel, 64 bits, --pie" main "kernel;" CYRIUS_ELF64_KERNEL=1 CYRIUS_PIE=1
w "Intel macOS" main - CYRIUS_MACHO=1
w "Windows" main_win - $E1
w "Windows, without dead code" main_win - CYRIUS_DCE=1
w "agnos, ELF" main - CYRIUS_TARGET_AGNOS=1
w "agnos, FAE" main - CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1
w "agnos, FAE without DUST" main - CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 CYRIUS_DUST=0
w "aarch64 Linux" main_aarch64 - $E1
w "aarch64 Linux, --pie" main_aarch64 - CYRIUS_PIE=1
w "aarch64 kernel" main_aarch64 "kernel;" $E1
w "Apple macOS" main_aarch64 - CYRIUS_MACHO_ARM=1
w "riscv64 Linux" main_riscv64 - $E1
w "riscv64 Linux, --pie" main_riscv64 - CYRIUS_PIE=1
w "riscv64 kernel" main_riscv64 "kernel;" $E1
w "riscv64 kernel, flat" main_riscv64 "kernel;" CYRIUS_KERNEL_FLAT=1

awk 'BEGIN { for (i = 0; i < 4000; i++) printf "export const name%d = \"%s\";\n", i, "abcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyzabcdefghijklmnopqrstuvwxyz" }' > "$T/p.ts"
x=0; "$T/r/main" --emit-js < "$T/p.ts" > "$T/o" 2> "$T/e" || x=$?
y=0; "$T/g/main" --emit-js < "$T/p.ts" > "$T/o2" 2> "$T/e2" || y=$?
if [ "$x$y" = 00 ] && [ "$(grep -c '^export const name[0-9]* = "[a-z]*";$' "$T/o")" = 4000 ] && cmp -s "$T/o" "$T/o2"; then ok "J JavaScript, $(wc -c < "$T/o") bytes"
else bad "J JavaScript: rc $x and $y, $(wc -c < "$T/o") and $(wc -c < "$T/o2") bytes, $(grep -c '^export const' "$T/o") lines of 4000"; fi

limited() { ( ulimit -v "$1" || exit 3; shift; exec "$@" ); }
echo 'syscall(60, 42);' > "$T/p.cyr"
for d in $(drivers here=direct); do
    x=0; limited 560000 "$T/r/$d" < "$T/p.cyr" > "$T/o" 2> "$T/e" || x=$?
    if [ "$x" = 0 ] && [ -s "$T/o" ]; then ok "M $d"; else bad "M $d: a program of one line, under ulimit -v 560000: rc $x: $(head -c 160 "$T/e")"; fi
done

printf 'var big[25000000] = {1};\nsyscall(60, 42);\n' > "$T/p.cyr"
x=0; limited 650000 "$T/r/main" < "$T/p.cyr" > "$T/o" 2> "$T/e" || x=$?
if [ "$x" = 1 ] && [ ! -s "$T/o" ] && grep -q '^error: cannot map 2000[0-9]* bytes for the output (the system refused it; check ulimit -v)$' "$T/e"; then ok "R 200 MB of output, refused by name"
else bad "R 200 MB of output under ulimit -v 650000: rc $x, $(wc -c < "$T/o") bytes: $(head -c 200 "$T/e")"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: each block has the size that its user says, and a compile asks for no more"
