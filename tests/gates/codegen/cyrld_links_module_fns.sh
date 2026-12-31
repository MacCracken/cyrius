#!/bin/sh
# tests/gates/codegen/cyrld_links_module_fns.sh — 6.8.5
#
# WHAT cyrld LINKS OUT OF SEVERAL `object;` MODULES COMPUTES WHAT THE SAME SOURCE COMPUTES IN ONE UNIT.
#
# THE DEFECTS. address: cyrld keeps the fns that something reaches and packs them. It looked for calls and jumps alone, so
# a fn that is only reached through its address (`&f`, a closure in a closure, what an `async fn` runs) was dropped. The
# address then named other code or none: exit 139, and the linker had said nothing.
# names: a closure's fn (`__clNNNNN`, a number counted in one unit), the two fns that stop a program without memory
# (6.8.5) and the helpers a derive writes once per unit (`_cy_..`) were GLOBAL symbols of the object. Two modules that each
# made a closure of the same number, or each derived a codec, were "duplicate strong definition of ..", and with 6.8.5's
# stop so were any two that each made a capturing closure or each had an `async fn`. An object whose files each have a
# private fn of one name defined that name twice: neither cyrld nor GNU ld took it.
# unused: a call through a `dyn` leaves the trait's member in the object as an undefined symbol that nothing uses, and
# cyrld refused it: "unresolved reference to 'dyn Show.sh'".
# moved: cyrld drops what nothing reaches and moves the rest together. The calls of a fn compiled before them had no
# relocation, so it took each byte E8 or E9 for a call and changed the four behind it: a constant that holds one was another
# in the linked program, with nothing said. A body inside a fn that nothing calls (an `#inline` generic's instance) was dropped
# from between a conditional jump and its landing: exit 139. And a call of a fn that is defined again was to its first
# body, which has no symbol: exit 139.
# large: of an object over 1 MiB the first 1,048,576 bytes were read: "module has no _cyrius_init - cannot link".
#
# THE FIX. `dce_scan_fn` (programs/cyrld.cyr) follows `lea r, [rip + d]` too. EMITELF_OBJ (src/backend/x86/fixup.cyr) gives a
# fn the compiler made for one unit a LOCAL symbol (`_fxo_own`), in front of the GLOBAL ones (`_fxo_order`). `merge_symbols`
# (programs/cyrld.cyr) asks for a definition only of a name that a relocation uses (`sym_used`). An object has a relocation
# for each direct call (`_obj_site`, src/backend/x86/emit.cyr; its place in .text, `text_va`), so cyrld writes nowhere else;
# what a jump passes over stays (`dce_jump`). It reads an object whole.
#
# ROWS. Each program is compiled as modules, linked in the orders given, and run; its exit code is the one the sources
# give as one unit, which is compiled and run beside it. `table` reads an object's symbols, and has GNU ld take two of them.
#
# mutant: address_not_followed programs/cyrld.cyr dce_scan_fn "if (op == 0x8D && p + 6 <= end) {" => "if (op == 0x8D && p + 6 <= 0) {" -> "address: the filed program"
# mutant: address_one_byte_off programs/cyrld.cyr dce_scan_fn "& 0xC7) == 5)" => "& 0xC7) == 4)" -> "address: a table"
# mutant: closure_name_global src/backend/x86/fixup.cyr _fxo_own "    if (_fn_is_closure(S, fi) == 1) { return 1; }\n" => "" -> "names: two closures of one number"
# mutant: stop_global src/backend/x86/fixup.cyr _fxo_own "    if (_nmem_own(fi) == 1) { return 1; }\n" => "" -> "names: the filed programs"
# mutant: twin_global src/backend/x86/fixup.cyr _fxo_own "    if ((GFLG(S, fi) & 192) == 192) { return 1; }\n" => "" -> "names: a private fn of one name in two files"
# mutant: local_taken_for_global programs/cyrld.cyr find_fn_by_name "if (load64(&FN_LOCAL + fi * 8) == 0) {" => "if (fi >= 0) {" -> "names: a private fn beside a public one"
# mutant: helper_global src/backend/x86/fixup.cyr _fxo_own "return _dl_dshared(S + 0xEC00000 + L64(_fnt_names + fi * 8));" => "return 0;" -> "names: a derived codec each"
# mutant: globals_first src/backend/x86/fixup.cyr _fxo_order "if (_fxo_own(S, fi) == 1) {" => "if (_fxo_own(S, fi) == 2) {" -> "names: the filed programs"
# mutant: call_by_old_index src/backend/x86/fixup.cyr EMITELF_OBJ "            var sym_idx = L64(symix + idx * 8);         # function symbol index\n" => "            var sym_idx = fsym0 + idx;\n" -> "names: the filed programs"
# mutant: address_by_old_index src/backend/x86/fixup.cyr EMITELF_OBJ "            var sym_idx = L64(symix + idx * 8);\n" => "            var sym_idx = fsym0 + idx;\n" -> "names: the filed programs"
# mutant: count_of_a_byte src/backend/x86/fixup.cyr EMITELF_OBJ "store8(O + op + 1, (first_global >> 8) & 0xFF);" => "store8(O + op + 1, 0);" -> "table: 300 closures"
# mutant: unused_wanted programs/cyrld.cyr merge_symbols "if (sym_used(mi, si) == 0) { skip_gsym = 1; }" => "" -> "unused: a call through a dyn"
# mutant: used_not_wanted programs/cyrld.cyr sym_used "== si) { return 1; }" => "== si) { return 0; }" -> "unused: a call of a fn"
# mutant: call_not_recorded src/backend/x86/emit.cyr ECALLTO "    _obj_site(S, cp);\n" => "" -> "moved: a call past a fn"
# mutant: first_body_called src/backend/x86/fixup.cyr EMITELF_OBJ "_fxo_def(coff + 4 + _fxo_rel(coff)) - 4);" => "coff + _fxo_rel(coff));" -> "moved: a fn defined again"
# mutant: fn_moves_apart programs/cyrld.cyr text_va "load64(&FN_MERGED_OFF + fi * 8) + mod_off - st;" => "load64(&MOD_TEXT_BASE + mi * 8) + mod_off;" -> "moved: a call past a fn"
# mutant: between_dropped programs/cyrld.cyr dce_jump "if (o > lo && o < hi) { dce_enqueue(fi); }" => "" -> "moved: a body inside a fn"
# mutant: tail_call_keeps_all programs/cyrld.cyr dce_jump "if (t == hi || " => "if (" -> "moved: a tail call"
# mutant: first_mebibyte programs/cyrld.cyr load_module "file_read_whole(path, &n);" => "file_read_whole(path, &n); if (n > 1048576) { memset(buf + 1048576, 0, n - 1048576); n = 1048576; }" -> "large: "
# CHANGELOG [6.8.5]
#
# Exit 77 = no binutils, named: the other rows are green then.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=cyrld_links_module_fns
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_RELEASE CYRIUS_KERNEL CYRIUS_MACHO CYRIUS_MACHO_ARM CYRIUS_PIE CYRIUS_POISON \
    CYRIUS_SYMS CYRIUS_TARGET_AGNOS CYRIUS_TARGET_EFI CYRIUS_TARGET_WIN CYRIUS_WX
export CYRIUS_ASYNC=1
ulimit -c 0 2> /dev/null || true
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
"$CC" < programs/cyrld.cyr > "$T/cyrld" 2> "$T/err" && [ -s "$T/cyrld" ] && chmod +x "$T/cyrld" \
    || { echo "FAIL: $G: programs/cyrld.cyr did not build: $(grep -m1 '^error' "$T/err")"; exit 1; }

# run <program>: its exit code in RC, what it wrote to stderr in $T/said
run() {
    chmod +x "$1"; RC=0
    timeout 10 "$1" > /dev/null 2> "$T/said" || RC=$?
}
# linked <label> <module>...: each $T/<module>.cyr compiled, and all linked in this order into $T/exe; 1 = said why not
linked() {
    l=$1; shift
    objs=""
    for m in "$@"; do
        rc=0; "$CC" < "$T/$m.cyr" > "$T/$m.o" 2> "$T/err" || rc=$?
        if [ "$rc" -ne 0 ] || [ ! -s "$T/$m.o" ]; then bad "$l: module $m did not build: $(grep -m1 '^error' "$T/err")"; return 1; fi
        objs="$objs $T/$m.o"
    done
    rc=0; "$T/cyrld" -o "$T/exe" $objs > "$T/plan" 2> "$T/err" || rc=$?
    if [ "$rc" -ne 0 ]; then bad "$l: cyrld exits $rc: $(head -1 "$T/err")"; return 1; fi
    return 0
}
# row <label> <exit code wanted> <module>...
row() {
    l=$1; want=$2; shift 2
    linked "$l" "$@" || return 0
    run "$T/exe"
    if [ "$RC" -eq "$want" ]; then ok "$l: $want"; else bad "$l: exits $RC, want $want"; fi
}
# both <label> <exit code wanted> <main module> <module>: linked in the two orders
both() {
    row "$1" "$2" "$3" "$4"
    row "$1, linked the other way" "$2" "$4" "$3"
}
# stops <label> <line wanted> <module>...: out of memory, exit 70 with that line and no other
stops() {
    l=$1; want=$2; shift 2
    linked "$l" "$@" || return 0
    run "$T/exe"
    if [ "$RC" -eq 70 ] && [ "$(cat "$T/said")" = "$want" ]; then ok "$l: 70, '$want'"; else bad "$l: exits $RC and says '$(head -1 "$T/said")', want 70 and '$want'"; fi
}
# unit <label> <exit code wanted> <module>...: the same sources as one unit, in an order one unit takes
unit() {
    l=$1; want=$2; shift 2
    for m in "$@"; do grep -v '^object;$' "$T/$m.cyr"; done > "$T/unit.cyr"
    rc=0; "$CC" < "$T/unit.cyr" > "$T/unit" 2> "$T/err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$T/unit" ]; then bad "$l: one unit did not build: $(grep -m1 '^error' "$T/err")"; return; fi
    run "$T/unit"
    if [ "$RC" -eq "$want" ]; then ok "$l: $want as one unit"; else bad "$l: one unit exits $RC, want $want"; fi
}

# --- address: the filed program, then the other places that hold one
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
fn seven(p): i64 { return p + 7; }
fn addr(): i64 { return fncall1(&seven, 3); }
syscall(60, addr());
EOS
row "address: the filed program" 10 a
unit "address: the filed program" 10 a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
fn t1(x): i64 { return x + 1; }
fn t2(x): i64 { return x * 2; }
fn t3(x): i64 { return x * 3; }
var tab: i64[2];
var gp = &t1;
struct H { f; g; }
var h = H { &t3, &t1 };
fn go(): i64 {
    store64(&tab, &t2);
    store64(&tab + 8, gp);
    return fncall1(load64(&tab), 5) * 100 + fncall1(load64(&tab + 8), 2) * 10 + fncall1(h.f, 3) - 950;
}
syscall(60, go());
EOS
row "address: a table, a global, a struct's field" 89 a
unit "address: a table, a global, a struct's field" 89 a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
fn go(): i64 {
    var plain = |x| x + 3;
    var out = |x| { var inn = |y| y * 2; return fncall1(inn, x) + 1; };
    return fncall1(plain, 4) * 10 + fncall1(out, 5);
}
syscall(60, go());
EOS
row "address: a closure in a closure" 81 a
unit "address: a closure in a closure" 81 a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
async fn a_one(k) { return k + 1; }
async fn a_two(k) { var z = await a_one(k); return z * 2; }
fn a_drive(C): i64 { var v = future_force(C); while (future_pending(C) == 1) { v = future_force(C); } return v; }
fn a_go(k): i64 { return a_drive(a_two(k)) + future_force(a_one(k)); }
EOS
cat > "$T/b.cyr" <<'EOS'
object;
alloc_init();
syscall(60, a_go(2));
EOS
both "address: what an async fn runs" 9 b a
unit "address: what an async fn runs" 9 a b

# --- names: two modules, each with fns of the compiler's own
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/fnptr.cyr"
var pool: i64[64];
var used = 0;
fn alloc(n): i64 { used = used + n; return &pool + used - n; }
fn c1_mk(k): i64 { var g = |x| x + k; return g; }
fn c1_call(g, x): i64 { return fncall1(g, x); }
EOS
cat > "$T/b.cyr" <<'EOS'
object;
fn m2_buf(): i64 { return alloc(8); }
fn f(k): i64 { var g = |x| x * k; return c1_call(g, 5) * 10 + c1_call(c1_mk(1), 1); }
syscall(60, f(3));
EOS
both "names: the filed programs" 152 b a
unit "names: the filed programs" 152 a b
sed 's/^object;$/&\nfn p1(): i64 { return 1; }\nfn p2(): i64 { return 2; }\nfn p3(): i64 { return 3; }\nfn p4(): i64 { return 4; }\nfn p5(): i64 { return 5; }\nfn p6(): i64 { return 6; }\nfn p7(): i64 { return 7; }\nfn p8(): i64 { return 8; }\nfn p9(): i64 { return 9; }/' \
    "$T/b.cyr" > "$T/c.cyr"
both "names: two closures of one number" 152 c a
ca=$(grep -ao '__cl[0-9]*' "$T/a.o" || true); cc=$(grep -ao '__cl[0-9]*' "$T/c.o" || true)
if [ -n "$ca" ] && [ "$ca" = "$cc" ]; then ok "names: they do have one number, $ca"
else bad "names: the closures are '$ca' and '$cc': the row above asks nothing"; fi
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
fn a_none(): i64 { ALLOC_MAX = 0; return 0; }
async fn a_one(k) { return k + 1; }
async fn a_two(k) { var z = await a_one(k); return z * 2; }
fn a_drive(C): i64 { var v = future_force(C); while (future_pending(C) == 1) { v = future_force(C); } return v; }
fn a_go(k): i64 { return a_drive(a_two(k)) + future_force(a_one(k)); }
fn a_shuts(k): i64 { var g = |x| x + k; return fncall1(g, 1); }
EOS
cat > "$T/b.cyr" <<'EOS'
object;
fn b_uses(): i64 { return alloc(8) + future_force(0) + future_pending(0); }
async fn b_one(k) { return k + 5; }
async fn b_two(k) { var z = await b_one(k); return z * 3; }
fn b_go(k): i64 { return a_drive(b_two(k)) + future_force(b_one(k)) + a_go(k); }
alloc_init();
syscall(60, b_go(2));
EOS
both "names: an async fn each" 37 b a
unit "names: an async fn each" 37 a b
sed 's/^syscall.*/a_none();\nsyscall(60, future_force(b_one(2)));/' "$T/b.cyr" > "$T/c.cyr"
stops "names: no memory for the second module's Future" "out of memory: a Future's object" c a
sed 's/^syscall.*/a_none();\nsyscall(60, a_shuts(2));/' "$T/b.cyr" > "$T/c.cyr"
stops "names: no memory for the first module's closure" "out of memory: a closure's environment" c a
cat > "$T/a.cyr" <<'EOS'
object;
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/bayan.cyr"
#derive(Serialize)
#derive(Deserialize)
struct Pa { x: i64; ok: bool; }
fn a_go(): i64 { var p: Pa = Pa_from_json_str("{\"x\": 4, \"ok\": true}"); return p.x + p.ok; }
EOS
cat > "$T/b.cyr" <<'EOS'
object;
#derive(Serialize)
#derive(Deserialize)
struct Pb { x: i64; ok: bool; }
fn b_go(): i64 { var p: Pb = Pb_from_json_str("{\"x\": 5, \"ok\": true}"); return p.x + p.ok; }
alloc_init();
syscall(60, b_go() * 10 + a_go());
EOS
both "names: a derived codec each" 65 b a
unit "names: a derived codec each" 65 a b

mkdir "$T/p" "$T/q"
printf 'private\nfn _helper(x): i64 { return 1 + x; }\npublic fn a_entry(): i64 { return _helper(0); }\n' > "$T/p/a.cyr"
printf 'private\nfn _helper(x): i64 { return 7 + x; }\npublic fn b_entry(): i64 { return _helper(0); }\n' > "$T/p/b.cyr"
cp "$T/p/a.cyr" "$T/q/a.cyr"; grep -v '^private$' "$T/p/b.cyr" > "$T/q/b.cyr"
for d in p q; do printf 'object;\ninclude "a.cyr"\ninclude "b.cyr"\nsyscall(60, a_entry() * 10 + b_entry());\n' > "$T/$d/m.cyr"; done
twins() { # <directory> <label>: the module and the unit are compiled from that directory
    here=$PWD; cd "$T/$1" || return 0
    rc=0; "$CC" < m.cyr > "$T/a.o" 2> "$T/err" || rc=$?
    [ "$rc" -ne 0 ] || "$T/cyrld" -o "$T/exe" "$T/a.o" > "$T/plan" 2> "$T/err" || rc=$?
    grep -v '^object;$' m.cyr > "$T/unit.cyr"; urc=0; "$CC" < "$T/unit.cyr" > "$T/unit" 2> /dev/null || urc=$?
    cd "$here" || exit 1
    if [ "$rc" -ne 0 ] || [ "$urc" -ne 0 ]; then bad "$2: rc $rc, $urc: $(head -1 "$T/err")"; return 0; fi
    run "$T/unit"; u=$RC
    run "$T/exe"
    if [ "$RC" -eq 17 ] && [ "$u" -eq 17 ]; then ok "$2: 17, as one unit"; else bad "$2: exits $RC, as one unit $u, want 17"; fi
}
twins p "names: a private fn of one name in two files"
twins q "names: a private fn beside a public one of its name"

# --- unused: an undefined name is missing when something uses it
cat > "$T/a.cyr" <<'EOS'
object;
trait Show { fn sh(self): i64; }
struct P { a; b; }
impl Show for P { fn sh(self): i64 { return self.a * 10 + self.b; } }
fn shown(d: dyn Show): i64 { return d.sh(); }
fn go(): i64 { var p = P { 4, 2 }; return shown(&p); }
syscall(60, go());
EOS
row "unused: a call through a dyn" 42 a
unit "unused: a call through a dyn" 42 a
printf 'object;\nfn f(): i64 { return nobody(1); }\nsyscall(60, f());\n' > "$T/a.cyr"
rc=0; "$CC" < "$T/a.cyr" > "$T/a.o" 2> "$T/err" || rc=$?
[ "$rc" -ne 0 ] || "$T/cyrld" -o "$T/exe" "$T/a.o" > "$T/plan" 2> "$T/err" || rc=$?
if [ "$rc" -eq 1 ] && [ "$(head -1 "$T/err")" = "error: unresolved reference to 'nobody'" ]; then ok "unused: a call of a fn no module has is still refused"
else bad "unused: a call of a fn no module has: rc $rc: $(head -1 "$T/err")"; fi

# --- moved: `dead` is dropped from between each two of these
cat > "$T/a.cyr" <<'EOS'
object;
fn live(x): i64 { return x + 1; }
fn dead(x): i64 { return x * 3; }
fn k(): i64 { return 0xFFFFFF65E8000000; }
var t = 0 - 1;
t = t << 40;
t = t | 0x65E8000000;
var r = live(0);
if (k() != t) { r = r + 40; }
syscall(60, r);
EOS
row "moved: a constant with the byte E8" 1 a
unit "moved: a constant with the byte E8" 1 a
cat > "$T/a.cyr" <<'EOS'
object;
fn low(x): i64 { return x + 1; }
fn dead(x): i64 { return x * 3; }
fn high(x): i64 { return low(x) * 10; }
syscall(60, high(3));
EOS
row "moved: a call past a fn that is dropped" 40 a
if grep -q ' 1 dead ' "$T/plan"; then ok "moved: one is dropped there"; else bad "moved: nothing is dropped there, so the row above asks nothing: $(grep 'dce:' "$T/plan")"; fi
cat > "$T/a.cyr" <<'EOS'
object;
fn first(x): i64 { return x; }
fn dead1(x): i64 { return x * 7; }
fn g(x): i64 { return x + 1; }
fn h(x): i64 { return g(x) * 10; }
fn dead2(x): i64 { return x * 3; }
fn g(x): i64 { return x + 2; }
fn h2(x): i64 { return g(x) * 10; }
fn dead3(x): i64 { return x * 9; }
fn g(x): i64 { return x + 3; }
syscall(60, h(1) + h2(2) + first(1));
EOS
row "moved: a fn defined again" 91 a
unit "moved: a fn defined again" 91 a
grep -v '^fn first' "$T/a.cyr" | grep -v '^fn dead1' | sed 's/ + first(1)//' > "$T/b.cyr"
row "moved: a fn defined again, the first body the unit's first" 90 b
cat > "$T/a.cyr" <<'EOS'
object;
fn dead(x): i64 { return x * 3; }
fn inner<T>(x: T): i64 { var t = 0; for (var i = 0; i < 3; i += 1) { t = t + x * i + sizeof(T); } return t; }
#inline
fn outer<T>(x: T): i64 { return inner<T>(x) + sizeof(T); }
fn go(k): i64 { if (k == 1) { var a: i8 = 5; return outer<i8>(a); } return 7; }
syscall(60, go(1) * 10 + go(2));
EOS
row "moved: a body inside a fn that nothing calls" 197 a
unit "moved: a body inside a fn that nothing calls" 197 a
cat > "$T/a.cyr" <<'EOS'
object;
fn last(x): i64 { return x + 2; }
fn dead(x): i64 { return x * 3; }
fn tail(x): i64 { return last(x * 2); }
syscall(60, tail(4));
EOS
row "moved: a tail call" 10 a
if grep -q ' 1 dead ' "$T/plan"; then ok "moved: a tail call keeps its fn and no other"; else bad "moved: a tail call keeps what lies between: $(grep 'dce:' "$T/plan")"; fi

# --- large: 20 strings of 60,000 bytes in front of the symbols
i=0; s60=$(printf '%060000d' 0)
{ echo 'object;'; echo 'include "lib/string.cyr"'; while [ "$i" -lt 20 ]; do echo "var s$i = \"$i$s60\";"; i=$((i + 1)); done
  echo 'fn a_len(): i64 { return strlen(s0) + strlen(s19) - 120000; }'; } > "$T/a.cyr"
printf 'object;\nsyscall(60, a_len());\n' > "$T/b.cyr"
row "large: an object over 1 MiB" 3 b a
if [ "$(wc -c < "$T/a.o")" -gt 1048576 ]; then ok "large: it is over 1 MiB"; else bad "large: it is $(wc -c < "$T/a.o") bytes, so the row above asks nothing"; fi

# --- table: every LOCAL symbol before the first GLOBAL one, whose index the header has; and another linker
CANT=""
for t in readelf objcopy ld; do command -v "$t" > /dev/null 2>&1 || CANT="$CANT $t"; done
if [ -z "$CANT" ]; then
    { echo 'object;'; echo 'include "lib/fnptr.cyr"'; echo 'var t = 0;'; i=0
      while [ "$i" -lt 300 ]; do echo "fn n$i(k): i64 { var g = |x| x + $i; return fncall1(g, k); }"; i=$((i + 1)); done; } > "$T/a.cyr"
    rc=0; "$CC" < "$T/a.cyr" > "$T/a.o" 2> "$T/err" || rc=$?
    readelf -sW "$T/a.o" > "$T/syms" 2>&1 || true
    nl=$(grep -c ' LOCAL ' "$T/syms" || true); after=$(sed -n '/ GLOBAL /,$p' "$T/syms" | grep -c ' LOCAL ' || true)
    info=$(readelf -SW "$T/a.o" 2> /dev/null | awk '/ \.symtab /{print $(NF - 1)}')
    if [ "$rc" -eq 0 ] && [ "$nl" -gt 300 ] && [ "$after" -eq 0 ] && [ "$info" = "$nl" ]; then ok "table: 300 closures: $nl LOCAL symbols, then the GLOBAL ones, and the header says so"
    else bad "table: 300 closures: rc $rc, $nl LOCAL symbols, $after of them behind a GLOBAL one, the header says $info"; fi
    # _cyrius_init is a GLOBAL name of every object, for a C program's launcher: GNU ld takes two once one keeps its own to itself
    printf 'object;\nfn alloc(n): i64 { return n; }\nfn a_mk(k): i64 { var g = |x| x + k; return g; }\n' > "$T/a.cyr"
    printf 'object;\nfn b_buf(): i64 { return alloc(8); }\nfn b_mk(k): i64 { var g = |x| x * k; return g; }\n' > "$T/b.cyr"
    rc=0; { "$CC" < "$T/a.cyr" > "$T/a.o" && "$CC" < "$T/b.cyr" > "$T/b.o"; } 2> "$T/err" || rc=$?
    objcopy -L _cyrius_init "$T/b.o" "$T/b2.o" 2> "$T/err" || rc=$?
    ld -r -o "$T/ab.o" "$T/a.o" "$T/b2.o" 2> "$T/err" || rc=$?
    if [ "$rc" -eq 0 ]; then ok "table: GNU ld takes two objects that each make a capturing closure"; else bad "table: GNU ld on two objects that each make a capturing closure: rc $rc: $(head -1 "$T/err")"; fi
    printf 'object;\nfn low(x): i64 { return x * 3; }\nfn high(x): i64 { return low(x) + 1; }\n' > "$T/a.cyr"
    rc=0; "$CC" < "$T/a.cyr" > "$T/a.o" 2> "$T/err" || rc=$?
    ld -shared -o "$T/a.so" "$T/a.o" 2> "$T/err" || rc=$?
    if [ "$rc" -eq 0 ]; then ok "table: GNU ld makes a shared object of calls inside one"; else bad "table: GNU ld -shared on calls inside one object: rc $rc: $(head -1 "$T/err")"; fi
fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL $G: $GATE_FAILS of $((GATE_FAILS + GATE_ROWS)) rows"; exit 1; fi
echo "PASS $G: $GATE_ROWS rows, what cyrld links computes what the sources compute as one unit"
if [ -n "$CANT" ]; then echo "SKIP: $G: the rows \`table\` need$CANT"; exit 77; fi
exit 0
