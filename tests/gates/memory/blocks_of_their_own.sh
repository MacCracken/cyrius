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
#                the real compiler. The judge's block for the output is full of 0xAA, so a byte that the writer leaves
#                out shows too: a pad is written, and not taken for zero because the block is new
#   J            JavaScript, whose buffer doubles as the text grows
#   T            the tokens' values and places (util.cyr `_tok_room`), cut to the last token: no right program is read past
#                it, and the parser asks for room before it writes behind it (an enum's payload, a generic's check)
#   D            programs cut short: the parser looks past the last token then and finds zeros there (`_TOK_PAST`), three
#                for each step that `_wd_eof_tick` lets it make at the least
#   G            a program so dense that the tables grow: each token keeps its value and its line
#   M <driver>   a program of one line compiles in 560,000 KiB of address space (1,610,000 through 6.8.8)
#   K            no read names more than 256 KiB: Windows touches the whole buffer that a read names, so a source file read
#                into what was left of 64 MiB would take that much memory there
#   R            a file that the system has no room for is refused by name, and nothing is written
#
# mutant: kernel32_pad src/backend/x86/fixup.cyr EMITELF_KERNEL "(shdr_off + shnum * shentsize + 7) & (0 - 8)" => "shdr_off + shnum * shentsize" -> "W kernel, 32 bits"
# mutant: macos_page src/backend/macho/emit_x86.cyr EMITMACHO_EXEC "_output_open(S, seg_filepg, _gv_isz)" => "_output_open(S, seg_filesz, _gv_isz)" -> "W Intel macOS"
# mutant: dust_not_counted src/backend/fae/emit.cyr EMITFAE "        end = dat + du;\n" => "" -> "W agnos, FAE"
# mutant: padding_left src/backend/fae/emit.cyr EMITFAE "_wzero_to(O, 4096 + cp, dfoff);" => "" -> "W agnos, FAE"
# mutant: shared_symbols src/backend/x86/fixup.cyr EMITELF_SHARED "_output_open(S, filesz, _gv_isz)" => "_output_open(S, dynsym_off, _gv_isz)" -> "W shared object"
# mutant: a_gib_again src/backend/common/runtime.cyr _output_open "_mem_block(filesz, " => "_mem_block(_output_cap, " -> "M main"
# mutant: whole_rest_named src/frontend/lex/readfile.cyr READFILE "if (want > 262144) { want = 262144; }" => "if (want > 67108864) { want = 262144; }" -> "K"
# mutant: js_moves src/backend/js/emit.cyr _js_grow "    _js_buf = p;\n" => "    if (_js_buf == 0) { _js_buf = p; }\n" -> "J"
# mutant: no_room_for_payload src/frontend/parse/types/enum_union.cyr _eu_fold "    _tok_need(S, n + x);\n" => "" -> "T"
# mutant: no_room_for_check src/frontend/parse/fn/stub_check.cyr _gk_parse "if (_tok_room(S, c0 + m + 1) == 0) { return 0; }" => "" -> "T"
# mutant: no_zeros_behind src/common/util.cyr - "var _TOK_PAST = 65536;" => "var _TOK_PAST = 0;" -> "D"
# mutant: steps_past_the_zeros src/common/util.cyr _wd_eof_tick "if (_wd_eof > 20000) {" => "if (_wd_eof > 200000) {" -> "D"
# mutant: lines_left_behind src/common/util.cyr _tok_room "_tkl = _tok_grow(S, _tkl, c);" => "_tkl = _mem_block((c + _TOK_PAST) * 8, 0) - S;" -> "G"
# mutant: values_left_behind src/common/util.cyr _tok_room "_tkv = _tok_grow(S, _tkv, c);" => "_tkv = _mem_block((c + _TOK_PAST) * 8, 0) - S;" -> "G"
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
R="$T/t/src/backend/common/runtime.cyr"
a=$(grep -c '^    return _output_base;$' "$R")
[ "$a" = 1 ] || { echo "FAIL: $G: runtime.cyr's _output_open is not as this gate knows it ($a lines)"; exit 1; }
sed -i 's/^    return _output_base;$/    var fi = 0; while (fi < filesz) { store8(_output_base + fi, 170); fi = fi + 1; }\n    return _output_base;/' "$R"
for d in $(drivers here=direct); do
    drv_cc "$d" "$T/r" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    ( cd "$T/t" && "$CC" < "src/$d.cyr" > "$T/g/$d" 2> "$T/err" ) && [ -s "$T/g/$d" ] || { echo "FAIL: $G: src/$d.cyr with the missing pages does not build: $(grep -a -m1 error "$T/err")"; exit 1; }
    chmod +x "$T/g/$d"
done

# ... and two in which the token tables are cut to the last token as the parser starts: $T/g/last with the zeros behind
# it, $T/g/end with none
cat >> "$U" <<'X'
fn _tok_cut(S): i64 {
    var n = GTCNT(S);
    var v = _mem_block((n + _TOK_PAST) * 8, "x");
    _wcopy(v, S + _tkv, n * 8);
    _tkv = v - S;
    v = _mem_block((n + _TOK_PAST) * 8, "x");
    _wcopy(v, S + _tkl, n * 8);
    _tkl = v - S;
    _tok_cap = n;
    return 0;
}
X
sed -i 's/^LEX(S);$/LEX(S); _tok_cut(S);/' "$T/t/src/main.cyr"
a=$(grep -c '^LEX(S); _tok_cut(S);$' "$T/t/src/main.cyr"); b=$(grep -c '^var _TOK_PAST = [0-9]*;' "$U")
[ "$a$b" = 11 ] || { echo "FAIL: $G: the lexer's call or _TOK_PAST is not as this gate knows it ($a, $b lines)"; exit 1; }
for v in last end; do
    [ "$v" = last ] || sed -i 's/^var _TOK_PAST = [0-9]*;/var _TOK_PAST = 0;/' "$U"
    ( cd "$T/t" && "$CC" < src/main.cyr > "$T/g/$v" 2> "$T/err" ) && [ -s "$T/g/$v" ] || { echo "FAIL: $G: the compiler whose tables end at the last token does not build: $(grep -a -m1 error "$T/err")"; exit 1; }
    chmod +x "$T/g/$v"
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

# same <compiler> <file>: the real compiler's exit code, bytes and words
same() {
    x=0; "$T/r/main" < "$2" > "$T/o" 2> "$T/e" || x=$?
    y=0; "$1" < "$2" > "$T/o2" 2> "$T/e2" || y=$?
    [ "$x" = "$y" ] && cmp -s "$T/o" "$T/o2" && cmp -s "$T/e" "$T/e2"
}
find tests/tcyr -name '*.tcyr' -size -12k | sort > "$T/all"
{ awk 'NR % 12 == 1' "$T/all"; xargs grep -lE ': stack|enum .*<|trait ' < "$T/all" | awk 'NR % 3 == 1'
  echo tests/tcyr/crossos/spelling_twins.tcyr; } | sort -u > "$T/some"
n=0; why=""
while read -r f; do
    n=$((n + 1)); same "$T/g/end" "$f" || { why="$why $f ($x, $y)"; }
done < "$T/some"
if [ "$n" -ge 50 ] && [ -z "$why" ]; then ok "T $n programs, no token read past the last"
else bad "T of $n programs (want 50 or more) these end otherwise with no token behind the last:$(echo "$why" | cut -c1-300)"; fi
n=0; why=""
grep -E '^tests/tcyr/(compiler|codegen)/' "$T/all" > "$T/cut"
while read -r f; do
    z=$(wc -c < "$f")
    for k in 3 5 7; do
        head -c $((z * k / 8 + k)) "$f" > "$T/p.cyr"
        n=$((n + 1)); same "$T/g/last" "$T/p.cyr" || { why="$why $f cut to $((z * k / 8 + k)) ($x, $y)"; }
    done
done < "$T/cut"
past=$(sed -n 's/^var _TOK_PAST = \([0-9]*\);.*/\1/p' src/common/util.cyr); steps=$(sed -n 's/^    if (_wd_eof > \([0-9]*\)) {.*/\1/p' src/common/util.cyr)
if [ "${past:-0}" -lt $((${steps:-65536} * 3)) ]; then bad "D ${past:-?} zeros behind the last token, and the parser may step ${steps:-?} times past it"; fi
if [ "$n" -ge 80 ] && [ -z "$why" ]; then ok "D $n programs cut short"
else bad "D of $n programs cut short (want 80 or more) these end otherwise:$(echo "$why" | cut -c1-300)"; fi
# the same tokens on the same lines, with room between them and without
awk 'BEGIN { print "var x=0;\nfn f(a): i64 { return a + 1; }"; for (i = 0; i < 30000; i++) print "x=" i % 10 ";"; print "syscall(60,f(x));" }' > "$T/p.cyr"
sed 's/^x=\(.\);$/x                     =                     \1  ;/' "$T/p.cyr" > "$T/q.cyr"
x=0; "$T/r/main" < "$T/q.cyr" > "$T/o" 2> "$T/e" || x=$?
y=0; "$T/g/main" < "$T/p.cyr" > "$T/o2" 2> "$T/e2" || y=$?
echo 'q=1;' > "$T/w"; sed '7r '"$T/w" "$T/p.cyr" > "$T/q.cyr"
z=0; "$T/g/main" < "$T/q.cyr" > "$T/o3" 2> "$T/e3" || z=$?
if [ "$x$y" = 00 ] && [ -s "$T/o" ] && cmp -s "$T/o" "$T/o2" && [ "$z" = 1 ] && grep -a -q '^error:<source>:8:1: ' "$T/e3"; then ok "G 120,000 tokens in $(wc -c < "$T/p.cyr") bytes"
else bad "G 120,000 tokens in $(wc -c < "$T/p.cyr") bytes: rc $y, $(wc -c < "$T/o2") bytes for $(wc -c < "$T/o"); with an error on line 8 rc $z: $(head -c 120 "$T/e3")"; fi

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

big=$(grep -rn 'syscall(SYS_READ, ' src --include='*.cyr' | grep -vE ', (want|4096|65536)\)' | grep -v 'b + n, 2097152 - n)' || true)   # the last: the command line, on Linux
n=$(grep -rc 'syscall(SYS_READ, ' src --include='*.cyr' | awk -F: '{ s += $2 } END { print s }')
if [ -z "$big" ] && [ "$n" -ge 7 ] && [ "$(grep -c '^        if (want > 262144) { want = 262144; }$' src/frontend/lex/readfile.cyr)" = 1 ]; then ok "K $n reads, of 256 KiB at most"
else bad "K a read names more than 256 KiB ($n reads): ${big:-READFILE has no bound}"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows: each block has the size that its user says, and a compile asks for no more"
