#!/bin/sh
# aarch64_short_addresses.sh — 6.8.7: an aarch64 Linux program makes the address of a global, a string and a fn with
# `adrp; add`, relative to the instruction; a `kernel;` image makes it with `movz; movk; movk`, the address itself. 6.8.8:
# a global that is read or written whole is `adrp; ldr` or `adrp; str`, the low half of its address in the load's own offset.
#
# WHY. Three words an address, and the third was 0 in every program: an image is under 2 GiB and starts at 4 MiB. The
# pair had written arm64 Mach-O and --pie images since 6.1.8. It counts from the 4 KiB page that the adrp stands on, so
# what can go wrong is at a page's edge, on either side. A kernel keeps the three: its start may run elsewhere than it is
# linked and means the linked address (platform/aarch64_kernel_fn_address.sh, row `copied`, runs that).
#
# ROWS (without qemu-aarch64 the rows that run a program are not run, and the gate ends in SKIP, exit 77)
#   form <mode>     each of the seven ways to an address, and one that is an operand (`x - &g`), read in the image: in a
#                   program all pairs and no three words, in a kernel (`kernel;` on the first line, behind every fn,
#                   CYRIUS_KERNEL=1) as many threes and no pair, in a --pie kernel pairs. The three words hold 0 until
#                   FIXUP writes them, and as an operand they were once read as that constant
#   whole <mode>    a global of each width read whole and written whole, signed and not, on 1,100 places in a row, so that
#                   the pairs stand on every word of a page and the globals at each offset: two words an access. A read
#                   of more bytes than the global has (the program's exit value from a `u8`) has its address made first,
#                   for a load counts its offset in its own size and such a global need not be aligned to that. So has a
#                   load through the address of one (`load32(&b)`, b an `i8`)
#   a53 <image>     no image has the words of Arm's fault 843419 (Cortex-A53, revision 0 to 4), wherever its adrp stands:
#                   `adrp xN`, a load or a store that leaves xN alone, and then, at once or behind one other word that
#                   leaves it alone, a load or a store at an offset from xN. Read in those programs and in the native
#                   compiler (emit.cyr `_a64_gmem` says why there is none)
#   same            the code of a program is the same with --pie and without
#   edges <mode>    a program with 700 globals, 1,500 strings of three bytes, 300 fns and 1,100 reads in a row reads each
#                   of them right. In the image: an adrp on the last and on the last but one word of a page and on the
#                   first one, a global at the last 8 bytes of a page and at the first, a string around that edge, and
#                   an address in front of the adrp and one behind it. CYRIUS_DCE=1 takes dead fns out between them.
#   far <mode>      a global behind 1.9 GB of zero ones, and one in the middle: read, stored and by its address
#   float <mode>    a float that is loaded goes straight into its register when an address comes next: the reader of what a
#                   word does with x0 (`_a64fr_xuse`) knows the adrp, as it knew the movz. The load went through x0
#   base            CYRIUS_KERNEL_BASE is a kernel's: a program is the same bytes with it
#   refused         `object;` and `shared;` have no aarch64 image: no output, exit 1
#
# mutant: kernel_short src/backend/aarch64/emit.cyr _a64_pcrel "if (L64(S + 0x18FCA0) == 0 || _pie_mode == 1) { return 1; }\n    return 0;" => "return 1;" -> "form kernel first"
# mutant: program_long src/backend/aarch64/emit.cyr _a64_pcrel "L64(S + 0x18FCA0) == 0 || _pie_mode == 1" => "_pie_mode == 1" -> "form CYRIUS_DCE=0"
# mutant: pie_kernel_long src/backend/aarch64/emit.cyr _a64_pcrel "L64(S + 0x18FCA0) == 0 || _pie_mode == 1" => "L64(S + 0x18FCA0) == 0" -> "form kernel pie"
# mutant: loads_long src/backend/aarch64/emit.cyr _a64_gmem "if (_a64_pcrel(S) == 1 && _a64_galigned(idx, sz) == 1) {" => "if (S == 0) {" -> "whole CYRIUS_DCE=0"
# mutant: over_wide_short src/backend/aarch64/emit.cyr _a64_galigned "if (n < (1 << sz)) { return 0; }" => "" -> "whole CYRIUS_DCE=0"
# mutant: offset_in_bytes src/backend/aarch64/fixup.cyr FIXUP_ADRP_LDR "    var sz = ldr_insn >> 30;\n" => "    var sz = 3;\n" -> "whole CYRIUS_DCE=0"
# mutant: sign_lost src/backend/aarch64/emit.cyr EVLOAD_W "{ op = 2; width = 0 - width; }" => "{ width = 0 - width; }" -> "whole CYRIUS_DCE=0"
# mutant: half_of_an_odd_address src/backend/aarch64/emit.cyr _a64_half "    return _a64_galigned(r, sz);" => "    return 1;" -> "whole CYRIUS_DCE=0"
# mutant: half_of_any_string src/backend/aarch64/emit.cyr _a64_half "if (r >> 56 == 1 && sz == 0) {" => "if (r >> 56 == 1) {" -> "edges CYRIUS_DCE=0"
# mutant: page_read_twice src/backend/aarch64/emit.cyr _a64_gmem "    return EW(S, 0x39000000 | (sz << 30) | (op << 22) | (r << 5));" => "    EW(S, 0x39000000 | (sz << 30) | (op << 22) | (r << 5));\n    if (op == 0) { return EW(S, 0xB9400029 & 0xFFFFFFFF); }\n    return 0;" -> "a53"
# mutant: page_of_the_add src/backend/aarch64/fixup.cyr FIXUP_ADRP_ADD "var pc_page = pc >> 12;" => "var pc_page = (pc + 4) >> 12;" -> "edges CYRIUS_DCE=0"
# mutant: page_of_the_word_before src/backend/aarch64/fixup.cyr FIXUP_ADRP_ADD "var pc_page = pc >> 12;" => "var pc_page = (pc - 4) >> 12;" -> "edges CYRIUS_DCE=0"
# mutant: low_half_of_words src/backend/aarch64/fixup.cyr FIXUP_ADRP_ADD "var low12 = addr & 0xFFF;" => "var low12 = addr & 0xFFC;" -> "edges CYRIUS_DCE=0"
# mutant: pages_cut src/backend/aarch64/fixup.cyr FIXUP_ADRP_ADD "var immhi = (page_diff >> 2) & 0x7FFFF;" => "var immhi = (page_diff >> 2) & 0xFFFF;" -> "far CYRIUS_DCE=0"
# mutant: moved_addresses_left src/backend/aarch64/fixup.cyr _a64_data "        sc = 1;\n" => "" -> "edges CYRIUS_DCE=1"
# mutant: moved_fns_left src/backend/common/dce_words.cyr _dce_word_compact "    _dcw_addrs(S);\n" => "" -> "edges CYRIUS_DCE=1"
# mutant: address_is_0 src/backend/common/operand_words.cyr _ow_k "    if (f >= 0) { if (L64(_fixup_base + f * 16) >= _ow_ks) { return 0; } }\n" => "" -> "form kernel first"
# mutant: adrp_unread src/backend/aarch64/emit.cyr _a64fr_xuse " || (w & 0x9F000000) == 0x90000000" => "" -> "float CYRIUS_DCE=0"
# CHANGELOG [6.8.7] [6.8.8]
set -u
ulimit -c 0
G=aarch64_short_addresses
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: $G: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
export WINEPREFIX="$T/wine"   # drivers.inc asks it of every gate that runs a program; no PE is run here
trap '_wine_down "$WINEPREFIX"; rm -rf "$T"' EXIT
unset CYRIUS_KERNEL CYRIUS_KERNEL_BASE CYRIUS_DCE CYRIUS_PIE CYRIUS_WX CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON 2>/dev/null || :
unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_MACHO CYRIUS_MACHO_ARM 2>/dev/null || :
D=$(drivers backend=aarch64 host=linux-x86_64)
drv_cc "$D" "$T" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
X="$T/$D"
RUNS=1; drv_runs "$D" || RUNS=0; CANT=$DRV_WHY
u() { od -An -v -tu8 -j"$2" -N8 "$1" | tr -d ' '; }

# addrs <image>: "<pairs> <threes> <of the pairs, those that end in a load or a store> <facts>", read from .text, the first section. The facts: `last` an adrp on the last word
# of its page, `last2` on the last but one, `first` on the first; `gend` / `gtop` an address of the data at the last 8
# bytes of a page, at the first one; `str` two of them that lie within 3 bytes on either side of an edge; `back` / `fwd`
# an address in front of its adrp, and one behind it; `far` one more than 1.7 GB behind.
addrs() {
    h=$(u "$1" 40); va=$(u "$1" $((h + 80))); off=$(u "$1" $((h + 88))); z=$(u "$1" $((h + 96)))
    od -An -v -tu4 -w4 -j"$off" -N"$z" "$1" | awk -v va="$va" -v z="$z" '
        function f(x) { if (!(x in had)) { had[x] = 1; facts = facts " " x } }
        { w = $1 + 0; pc = va + (NR - 1) * 4; r = w % 32 }
        { y = int(w / 16777216) % 64; b = int(w / 32) % 32 }
        a >= 0 && b == a && (int(w / 4194304) == 580 || y == 57 || y == 61) {         # add xD, xR, #n behind adrp xR, ldr, str
            n++; t = int(w / 1024) % 4096; p = pc - 4
            if (y == 57 || y == 61) { l++; t *= 2 ^ int(w / 1073741824) }
            t += page
            if (p % 4096 == 4092) f("last"); if (p % 4096 == 4088) f("last2"); if (p % 4096 == 0) f("first")
            if (t < p) f("back"); else f("fwd")
            if (t - p > 1700000000) f("far")
            if (t >= va + z) {
                if (t % 4096 == 4088) f("gend"); if (t % 4096 == 0) f("gtop")
                if (t % 4096 >= 4093) hi = 1; if (t % 4096 <= 2) lo = 1
            }
        }
        { a = -1 }
        w >= 2415919104 && int(w / 16777216) % 32 == 16 {                             # adrp xR
            a = r; d = (int(w / 32) % 524288) * 4 + int(w / 536870912) % 4; if (d >= 1048576) d -= 2097152
            page = (int(pc / 4096) + d) * 4096
        }
        {   op = int(w / 2097152)                                                      # movz / movn, movk lsl 16, movk lsl 32
            if (m == 3) { if (op != 1943 || r != mr) k++; m = 0 }                      # with a movk lsl 48 it is a constant
            if (op == 1684 || op == 1172) { m = 1; mr = r }
            else m = (m > 0 && op == 1940 + m && r == mr) ? m + 1 : 0
        }
        END { if (m == 3) k++; if (hi && lo) f("str"); print n + 0, k + 0, l + 0, facts " " }'
}
build() {   # build <row> <source> <out> [VAR=value]...
    bm=$1; bs=$2; bo=$3; shift 3; rc=0
    env X_=1 "$@" "$X" < "$bs" > "$bo" 2> "$T/e" || rc=$?
    [ "$rc" = 0 ] && [ -s "$bo" ] && { chmod +x "$bo"; return 0; }
    bad "$bm: does not compile, rc $rc: $(grep -a -m1 '^error' "$T/e" || true)"; return 1
}
runs() {   # runs <row> <program> <say>
    [ "$RUNS" = 1 ] || { ok "$1: read, not run: $3"; return 0; }
    rc=0; DRV_TIMEOUT=60 drv_run "$D" "$T" "$2" > "$T/o" 2>&1 < /dev/null || rc=$?
    if [ "$rc" = 0 ]; then ok "$1: $3"; else bad "$1: exit $rc: $(head -c 200 "$T/o" | tr '\n' ' ')"; fi
}

# ── form ──
cat > "$T/body" <<'EOT'
struct P { x: i64; y: i64; }
var g = 5; var gs: P = P { 1, 2 }; var e: i64[4]; var h = 0;
fn f(x): i64 { return x; }
fn all(v): i64 { h = v + g; gs.y = v; e[2] = v; var p = &f; var q = &g; var s = "ab"; return p + q + s + gs.y; }
fn from(x): i64 { return x - &g; }
all(3); from(&h);
EOT
{ echo 'kernel;'; cat "$T/body"; } > "$T/first.cyr"
{ sed '$d' "$T/body"; echo 'kernel;'; tail -1 "$T/body"; } > "$T/last.cyr"
{ cat "$T/body"; echo 'syscall(60, 0);'; } > "$T/user.cyr"
NP=0
for m in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_WX=0 CYRIUS_PIE=1; do
    build "form $m" "$T/user.cyr" "$T/p" "$m" || continue
    read -r n k l _ <<EOR
$(addrs "$T/p")
EOR
    [ "$m" = CYRIUS_DCE=0 ] && NP=$n
    if [ "$n" -ge 10 ] && [ "$k" = 0 ] && [ "$n" = "$NP" ] && [ "$l" -ge 2 ]; then ok "form $m: $n addresses, each of two words, $l of them a load's or a store's"
    else bad "form $m: $n addresses of two words (want $NP, 10 or more), $l of them a load's or a store's (want 2), and $k of three (want 0)"; fi
done
for m in "first X_=1 first" "last X_=1 last" "env CYRIUS_KERNEL=1 body" "dce CYRIUS_DCE=1 first" "pie CYRIUS_PIE=1 first"; do
    # shellcheck disable=SC2086 # three words
    set -- $m; f=$T/$3; [ -f "$f" ] || f=$f.cyr
    build "form kernel $1" "$f" "$T/p" "$2" || continue
    read -r n k l _ <<EOR
$(addrs "$T/p")
EOR
    if [ "$1" = pie ]; then w="$NP 1"; else w="0 $((NP + 1))"; fi   # the one more is the stack's, the image's first words
    if [ "$n $k" = "$w" ]; then ok "form kernel $1: $n addresses of two words, $k of three"
    else bad "form kernel $1: '$n $k' addresses of two words and of three, want '$w'"; fi
done

# ── whole ──
# a53s <image>: how often it has the words of the fault, its adrp on any word
a53s() {
    h=$(u "$1" 40); off=$(u "$1" $((h + 88))); z=$(u "$1" $((h + 96)))
    od -An -v -tu4 -w4 -j"$off" -N"$z" "$1" | awk '
        function mem(w) { return int(w / 134217728) % 2 == 1 && int(w / 33554432) % 2 == 0 }   # bits 27 and 25: 1, 0
        function at(w, r,  y) { y = int(w / 16777216) % 64; return (y == 57 || y == 61) && int(w / 32) % 32 == r }
        function wr(w, r) { return w % 32 == r && !(mem(w) && int(w / 4194304) % 4 == 0) }      # it may write xR
        function go(w,  g) { g = int(w / 67108864) % 8; return g == 5 }                          # a branch, a call
        { w = $1 + 0; if (NR > 3) look(); q[NR % 4] = w }
        END { for (i = 0; i < 3; i++) { NR++; w = 0; look(); q[NR % 4] = 0 } print n + 0 }
        function look(  p, x, y1, z1, r) {
            p = q[(NR - 3) % 4]; x = q[(NR - 2) % 4]; y1 = q[(NR - 1) % 4]; z1 = w
            if (p < 2415919104 || int(p / 16777216) % 32 != 16) return
            r = p % 32
            if (!mem(x) || wr(x, r)) return
            if (at(y1, r) || (!go(y1) && !wr(y1, r) && at(z1, r))) n++
        }'
}
{
    echo 'struct B5 { a: i32; b: u8; }'
    for i in 1 2 3; do
        echo "var a$i: u8 = $((200 + i)); var b$i: i8 = 0 - $i; var c$i: u16 = $((60000 + i)); var d$i: i16 = 0 - $((300 + i));"
        echo "var e$i: u32 = $((4000000000 + i)); var f$i: i32 = 0 - $((70000 + i)); var g$i = $((i * 1000003)); var h$i: f64 = $i.5; var s$i: B5 = B5 { $i, $i };"
    done
    echo 'fn sum(): i64 { return a1 + a2 + a3 + b1 + b2 + b3 + c1 + c2 + c3 + d1 + d2 + d3 + e1 + e2 + e3 + f1 + f2 + f3 + g1 + g2 + g3 + f64_to(h1 + h2 + h3) + s1.a + s2.b; }'
    echo 'fn put(v): i64 { a1 = v; b1 = 0 - v; c1 = v * 300; d1 = 0 - v * 300; e1 = v * 70000; f1 = 0 - v * 70000; g1 = v; h1 = h2; return 0; }'
    echo 'fn many(): i64 { var t = 0;'
    awk 'BEGIN { split("a b c d e f g", v, " "); for (i = 0; i < 1100; i++) printf "t = t + %s%d;\n", v[i % 7 + 1], i % 3 + 1 }'
    echo 'return t; }'
    echo 'fn go(): i64 {'
    # 606 - 6 + 180006 - 906 + 12000000006 - 210006 + 6000018 + 7 + 1 + 2
    echo "if (sum() != $((606 - 6 + 180006 - 906 + 12000000006 - 210006 + 6000018 + 7 + 3))) { return 1; }"
    echo "if (many() != $(awk 'BEGIN { split("200 0 60000 -300 4000000000 -70000 0", b, " "); split("1 -1 1 -1 1 -1 1000003", m, " "); for (i = 0; i < 1100; i++) { j = i % 7 + 1; t += b[j] + m[j] * (i % 3 + 1) } printf "%d", t }')) { return 2; }"
    echo 'put(9); if (a1 != 9 || b1 != 0 - 9 || c1 != 2700 || d1 != 0 - 2700 || e1 != 630000 || f1 != 0 - 630000 || g1 != 9 || h1 != 2.5) { return 3; }'
    echo 'if (a2 != 202 || b2 != 0 - 2 || c2 != 60002 || d2 != 0 - 302 || e2 != 4000000002 || f2 != 0 - 70002 || g2 != 2000006 || s1.a != 1) { return 4; }'
    echo 'if (s2.a != 2 || load8(&c2) != (60002 & 255) || (load32(&b2) & 255) != 254 || (load64(&a3) & 255) != 203 || load8("xyz") != 120) { return 5; }'
    echo 'return 0; }'
    echo 'var q: u8 = go(); var r: u8 = q;'   # r, the last one, is the exit value: eight bytes read where one is, at an odd place
} > "$T/whole.cyr"
for m in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_PIE=1; do
    build "whole $m" "$T/whole.cyr" "$T/p" "$m" || continue
    read -r n k l _ <<EOR
$(addrs "$T/p")
EOR
    if [ "$l" -lt 1140 ] || [ $((n - l)) -gt 6 ]; then bad "whole $m: $l of $n addresses in a load or a store, want 1,140 and all but 6"; continue; fi
    x=$(a53s "$T/p"); if [ "$x" = 0 ]; then ok "a53 whole $m"; else bad "a53 whole $m: $x times the words of the fault"; fi
    runs "whole $m" "$T/p" "$l of $n addresses in the load or the store"
done
rc=0; CYRIUS_DCE=1 "$X" < src/main_aarch64_native.cyr > "$T/n" 2> "$T/e" || rc=$?
if [ $rc -ne 0 ] || [ ! -s "$T/n" ]; then bad "a53 the native compiler: does not compile, rc $rc"; else
    read -r n k l _ <<EOR
$(addrs "$T/n")
EOR
    x=$(a53s "$T/n")
    if [ "$x" = 0 ] && [ "$l" -ge 5000 ]; then ok "a53 the native compiler: $l loads and stores behind an adrp"
    else bad "a53 the native compiler: $x times the words of the fault, in $l loads and stores behind an adrp (want 5,000)"; fi
fi

# ── edges ──
awk 'BEGIN {
    c = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    print "include \"lib/fnptr.cyr\""; print "var n = 0; var one = 1;"
    for (i = 0; i < 700; i++) printf "var g%d = %d;\n", i, i * 3 + 1
    for (i = 0; i < 300; i++) { printf "fn f%d(x): i64 { return x + %d; }\n", i, i; if (i % 7 == 0) printf "fn gone%d(x): i64 { var y = x * %d; return y - g%d; }\n", i, i + 3, i }
    print "fn reads(): i64 { var s = 0;"; for (i = 0; i < 1100; i++) print "s = s + one;"; print "return s; }"
    print "fn main(): i64 {"
    for (i = 0; i < 700; i++) { printf "if (g%d != %d) { n = n + 1; } if (load64(&g%d) != %d) { n = n + 1; }\n", i, i * 3 + 1, i, i * 3 + 1; if (i % 5 == 0) printf "g%d = %d; if (g%d != %d || g%d != %d) { n = n + 1; }\n", i, i + 9, i, i + 9, i + 1, i * 3 + 4 }
    for (i = 0; i < 1500; i++) { a = int(i / 52) + 1; b = i % 52 + 1; printf "if (load16(\"%s%s\") != %d) { n = n + 1; }\n", substr(c, a, 1), substr(c, b, 1), code(substr(c, a, 1)) + 256 * code(substr(c, b, 1)) }
    for (i = 0; i < 300; i++) printf "if (fncall1(&f%d, 5) != %d) { n = n + 1; }\n", i, i + 5
    print "if (reads() != 1100) { n = n + 1; }"
    print "if (n > 0) { return 1; } return 0; }"
    print "var r = main(); syscall(60, r);"
} function code(x) { return index("abcdefghijklmnopqrstuvwxyz", x) ? 96 + index("abcdefghijklmnopqrstuvwxyz", x) : 64 + index("ABCDEFGHIJKLMNOPQRSTUVWXYZ", x) }' > "$T/edges.cyr"
for m in CYRIUS_DCE=0 CYRIUS_DCE=1 "CYRIUS_WX=0" "CYRIUS_PIE=1" "CYRIUS_DCE=1 CYRIUS_WX=0 CYRIUS_PIE=1"; do
    # shellcheck disable=SC2086 # the assignments
    build "edges $m" "$T/edges.cyr" "$T/p" $m || continue
    case $m in *" "*) ;; *) cp "$T/p" "$T/edges.$m" ;; esac
    read -r n k l facts <<EOR
$(addrs "$T/p")
EOR
    miss=
    for w in last last2 first gend gtop str back fwd; do case " $facts " in *" $w "*) ;; *) miss="$miss $w" ;; esac; done
    if [ "$n" -lt 4500 ] || [ "$k" != 0 ] || [ -n "$miss" ]; then bad "edges $m: $n addresses of two words, $k of three; no address with:$miss"; continue; fi
    runs "edges $m" "$T/p" "$n addresses, over $(($(u "$T/p" $(($(u "$T/p" 40) + 96))) / 4096)) pages of code"
done

z=$(u "$T/edges.CYRIUS_DCE=0" 40); z=$(u "$T/edges.CYRIUS_DCE=0" $((z + 96)))
# head reads first: a tail that head leaves early dies of SIGPIPE, and pipefail ends the gate there
for w in CYRIUS_DCE=0 CYRIUS_PIE=1; do head -c $((176 + ${z:-0})) "$T/edges.$w" | tail -c +177 > "$T/text.$w"; done
if [ "${z:-0}" -gt 0 ] && cmp -s "$T/text.CYRIUS_DCE=0" "$T/text.CYRIUS_PIE=1"; then ok "same: $z bytes of code, with --pie and without"
else bad "same: the code with --pie is another than without"; fi

# ── far ──
cat > "$T/far.cyr" <<'EOT'
var a: u8[950000000]; var mid = 0; var b: u8[950000000]; var end: i64[2]; var tail = 0;
fn put(p, v): i64 { store64(p, v); return 0; }
fn main(): i64 {
    if (tail != 0 || mid != 0 || end[1] != 0) { return 1; }
    tail = 7; mid = 8; put(&end, 9); end[1] = 10; b[949999999] = 11; a[0] = 12;
    if (load64(&tail) != 7 || load64(&mid) != 8 || end[0] != 9 || load64(&end + 8) != 10) { return 2; }
    if (&tail - &end != 16 || &end - &b < 950000000 || &mid - &a < 950000000) { return 3; }
    if (load8(&b + 949999999) != 11 || load8(&a) != 12 || tail != 7) { return 4; }
    return 0;
}
var r = main(); syscall(60, r);
EOT
for m in CYRIUS_DCE=0 CYRIUS_DCE=1 CYRIUS_PIE=1; do
    build "far $m" "$T/far.cyr" "$T/p" "$m" || continue
    read -r n k l facts <<EOR
$(addrs "$T/p")
EOR
    case " $facts " in *" far "*) ;; *) bad "far $m: no address is more than 1.7 GB from its adrp ($n addresses)"; continue ;; esac
    runs "far $m" "$T/p" "$n addresses"
done

# ── float ──
cat > "$T/float.cyr" <<'EOT'
var F: f64[4]; var P: f64[4] = {1.0, 2.0, 3.0, 4.0};
fn k(p: *f64, n): i64 { var s: f64 = 0.0; var i = 0; while (i < n) { var x: f64 = p[i]; F[i] = x; s = s + x; i = i + 1; } return f64_to(s); }
var r = k(&P, 4); if (r == 10 && load64(&F + 24) == load64(&P + 24)) { r = 0; } else { r = 1; } syscall(60, r);
EOT
for m in CYRIUS_DCE=0 CYRIUS_PIE=1; do
    build "float $m" "$T/float.cyr" "$T/p" "$m" || continue
    # ldr d16 to d31, [x0, x1, lsl #3], and the same load into x0
    w=$(od -An -v -tx4 -w4 "$T/p" | awk '/^ fc6178[1-3][0-9a-f]$/ { d++ } /^ f86178[01][0-9a-f]$/ { x++ } END { print d + 0, x + 0 }')
    [ "$w" = "1 0" ] || { bad "float $m: '$w' loads into the float register and through x0, want '1 0'"; continue; }
    runs "float $m" "$T/p" "the element goes straight into its register"
done

# ── base, refused ──
if build base "$T/user.cyr" "$T/p" && build base "$T/user.cyr" "$T/q" CYRIUS_KERNEL_BASE=0x140300000; then
    if cmp -s "$T/p" "$T/q"; then ok "base: a program is the same with CYRIUS_KERNEL_BASE"; else bad "base: CYRIUS_KERNEL_BASE changes a program that is no kernel"; fi
fi
for w in object shared; do
    { echo "$w;"; cat "$T/body"; } > "$T/m.cyr"
    rc=0; "$X" < "$T/m.cyr" > "$T/p" 2> "$T/e" || rc=$?
    if [ "$rc" = 1 ] && [ ! -s "$T/p" ] && grep -aq '^error' "$T/e"; then ok "refused: $w; $(grep -a -m1 -o "error[^(]*" "$T/e" | cut -c1-70)"
    else bad "refused: $w; rc $rc, $(wc -c < "$T/p" | tr -d ' ') bytes: $(head -c 200 "$T/e")"; fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ "$RUNS" = 0 ]; then echo "SKIP: $G: $CANT, so no program was run; the $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: a program's addresses are pairs that count from the adrp's own page, at every edge of a page and 1.9 GB away; a kernel's are the linked ones"
exit 0
