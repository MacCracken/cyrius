#!/bin/sh
# tests/gates/diagnostics/field_offset_advice.sh — 6.7.21 (the user's D7, 2026-12-14;
# issues/archived/2026-12-02-field-offset-advice-is-wrong-for-a-typed-pointer.md, sharira's port, probe L7).
#
# THE DEFECT. `&x.f` is refused (6.7.13's D3 (b)) with "write `&x + offset` or reach it through a `*T`" — right for a
# struct value, wrong for the pointer library code holds its records by: with `p: *Bone` (a 52-byte record), `p + 40`
# steps 40 Bones (6.7.15's D23 A) and `&p + 40` is 40 bytes past p's own slot (6.7.11's D15), and both — like `var q:
# *Q4 = p + 36` — were silent. The filed repro wrote bone 0's rot.y as the advice said and overwrote bone 40's id.
#
# THE FIX (D7: add offsetof; the corrected advice and the two warnings ship with it, text only):
#   * `offsetof(T, f)` — a field path's byte offset, a compile-time integer wherever sizeof is (an expression, a const,
#     an enum value, an array size, a case label, `#assert`), through inline struct fields only; a `*T` / Str hop, a
#     scalar hop, an unknown field, a T that is no struct are refused by name. Contextual, not reserved: the builtin only
#     as `offsetof ( NAME ,` / `offsetof ( NAME <` with NAME no value in scope (src/frontend/parse/types/slice_type.cyr
#     `_ofs_*`). In a generic, offsetof(T, ..) makes the body a stub (its scalar calls refused, the note naming the line),
#     and so does offsetof(G<.., T, ..>, f.g) whose path steps through a field typed by T (`_gso_gen`, fn/def.cyr).
#   * the refusal's advice names its base (`_aff_say`, src/frontend/parse/expr/subscript.cyr): a `*T` "'p' is a '*Bone':
#     `p + n` steps n records and `&p` is the pointer's own address; add `offsetof(Bone, rot)` to an untyped copy", a
#     handle "write `h + offsetof(..)`", a value "write `&o + offsetof(..)`", anything else both readings;
#   * warning (i) (`_tps_warn`, src/frontend/parse/decl/gvar_init.cyr): a `*T` (T a struct) plus or minus an integer
#     stored into a `*U` of another struct or of another element size, at every site D18 (a) warns at (a declaration,
#     a zone global, an assignment to a local / parameter / global, a for step);
#   * warning (ii) (`_asw_post`, src/frontend/parse/expr/pexpr.cyr): `&p ± n` / `n + &p` with p a typed pointer or a
#     struct handle (a local, parameter, capture or global).
#
# AXES
#   R  the filed repro VERBATIM (after the include lines standing in for `cyrius build`'s prelude): compiles, its stderr
#      is exactly the one D18 warning on its correct line (no new warning: a `*T` step handed to a raw store builtin is
#      neither filed warning's shape), and it still prints what it printed — on the x86_64, aarch64, cx and PE compilers
#   A  the refusal's advice per base kind, exactly, once, no binary: a `*T` parameter, local, global, `self`; a handle
#      local and global; a nested field; `return &p.rot;` (the return path); a value local, parameter and global; the
#      fallback (an untyped base, a pointer hop, a method)
#   W  warning (i) at its L:C with its words at each site and spelling, the advice naming the `*T` operand (`p + i`,
#      `i +% bs`, `(bs) + i`); NOT on an untyped copy (D18's warning alone), a literal 0 step (`p + 0`, `0 + p`),
#      a scalar pointer's step (`*i32` into a `*Q4`, `*i64` into a `*u8`),
#      a `: *Q4` return of an untyped parameter, `&o + 40`, a same-struct step, `p - q`, an unstepped `p`, a same-size
#      scalar `*U`
#   M  warning (ii) at its L:C with its words for a `*T` parameter / local / global, a handle, `n + &p`, `(&p) - 8`,
#      `&p + 0 + 40`, a scalar `*i64`; NOT on `&o + 40`, `&p - &q`, `load64(&p)`, an array's `&a + 52`, a literal 0
#      step (`&p + 0`, `0 + &p`)
#   O  offsetof's refusals by name, once, no binary, in sync (a later error is still reported); a statement of one is
#      D11's "value discarded"; a generic using offsetof(T, ..) is a stub at i64 (the note names the line), fine at a
#      struct, and so is one whose path steps through a field typed by T inside a generic struct's arguments
#      (`Box<T>`'s `v.z`, `Pair<i64, T>`, `Box<Box<T>>`, `Out<T>`'s `w: In<T>`; the note at the T in the list), while
#      `offsetof(Box<T>, n)` and `Pair<T, Q4>`'s `b.z` keep their i64 base;
#      the program's own `fn offsetof` and `var offsetof` keep compiling; the array size is exact (`[0, 8)`);
#      an `#assert offsetof(..)` message stays out of the binary
#
# MUTATION LEDGER (2026-12-14, measured; a scratch copy of src/ with the one edit, its compiler built by build/cycc,
# this gate run as CYCC=<mutant>):
#   `_aff_say` printing the 6.7.13 advice again           -> RED A1-A13 (13 of 62)
#   `_tps_warn` answering 0                               -> RED W1-W10 (10 of 62)
#   `_asw_post` answering 0                               -> RED M1-M7 (7 of 62)
#   `_ofs_at` answering 0 (offsetof unrecognised)         -> RED O1-O19 (19 of 62: undefined function 'offsetof')
# The review's fixes (each measured RED against the compiler before it):
#   the advice's name read back as c36e6b584 read it        -> RED W13-W16 (4 of 66: `var a = i;` for `p + i`)
#   no literal-0 exemption (`_ie_zero` answering 0)         -> RED W17, M9 (2 of 70)
#   `_gso_gen` answering 0 (no stub through G<T>'s field)   -> RED O20-O24 (8 of 79: refused at the definition)
# CHANGELOG [6.7.21]
set -u
NAME=field_offset_advice
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: $NAME: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $NAME: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
WP="$D/wine"
WHM="$D/whome"
_d_down() {
  [ -d "$WP" ] || return 0
  _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
  WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
  WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
  rm -rf "$_ws" || true
}
trap '_d_down; rm -rf "$D"' EXIT
fails=0
rows=0
ok()  { rows=$((rows + 1)); }
bad() { rows=$((rows + 1)); echo "  FAIL: $NAME $1"; fails=$((fails + 1)); }

LEGS="x86_64 pe"
if "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> /dev/null && [ -s "$D/cc_a64" ]; then chmod +x "$D/cc_a64"; LEGS="$LEGS aarch64"
else bad "src/main_aarch64.cyr did not build"; fi
if "$CC" < src/main_cx.cyr > "$D/cc_cx" 2> /dev/null && [ -s "$D/cc_cx" ] && "$CC" < programs/cxvm.cyr > "$D/cxvm" 2> /dev/null && [ -s "$D/cxvm" ]; then
  chmod +x "$D/cc_cx" "$D/cxvm"; LEGS="$LEGS cx"
else bad "src/main_cx.cyr or programs/cxvm.cyr did not build"; fi
HAVE_QEMU=1; command -v qemu-aarch64 > /dev/null 2>&1 || { HAVE_QEMU=0; echo "  SKIP: the aarch64 runs (qemu-aarch64 is not installed; the compiles still run)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }
HAVE_WINE=1; command -v wine > /dev/null 2>&1 || { HAVE_WINE=0; echo "  SKIP: the PE runs (wine is not installed; the compiles still run)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); }

_cc() {   # <leg> <name>: $D/<name>.<leg> (+ .err); rc in $rc
  rc=0
  case $1 in
    x86_64)  timeout 60 "$CC" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    pe)      CYRIUS_TARGET_WIN=1 timeout 60 "$CC" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    aarch64) timeout 60 "$D/cc_a64" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
    cx)      timeout 60 "$D/cc_cx" < "$D/$2.cyr" > "$D/$2.$1" 2> "$D/$2.$1.err" || rc=$? ;;
  esac
}
_run() {   # <leg> <name>: stdout in $D/<name>.<leg>.out, the exit in $got ('-' where nothing here runs it)
  got=0
  case $1 in
    x86_64)  chmod +x "$D/$2.$1"; timeout 30 "$D/$2.$1" > "$D/$2.$1.out" 2> /dev/null || got=$? ;;
    aarch64) if [ "$HAVE_QEMU" = 0 ]; then got=-; return 0; fi
             chmod +x "$D/$2.$1"; timeout 60 qemu-aarch64 "$D/$2.$1" > "$D/$2.$1.out" 2> /dev/null || got=$? ;;
    cx)      timeout 60 "$D/cxvm" < "$D/$2.$1" > "$D/$2.$1.out" 2> /dev/null || got=$? ;;
    pe)      if [ "$HAVE_WINE" = 0 ]; then got=-; return 0; fi
             mkdir -p "$WHM"; cp "$D/$2.$1" "$D/$2.exe"
             (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
               WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 180 wine "./$2.exe" > "$D/$2.$1.out" 2> /dev/null) || got=$? ;;
  esac
}
_lines() { grep -c "^$2" "$1" 2> /dev/null || true; }
# <name> <want: the error line after `error:<source>:`> <what> <source> — refused once, that error, no binary.
refused() {
  printf '%b' "$4" > "$D/$1.cyr"
  _cc x86_64 "$1"
  n=$(_lines "$D/$1.x86_64.err" error)
  if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
  elif [ -s "$D/$1.x86_64" ]; then bad "$3: refused but emitted a binary"
  elif ! grep -qxF "error:<source>:$2" "$D/$1.x86_64.err"; then bad "$3: not the expected error: $(grep '^error' "$D/$1.x86_64.err" | head -2 | tr '\n' '|')"
  elif [ "$n" -ne 1 ]; then bad "$3: $n error lines (want 1): $(grep '^error' "$D/$1.x86_64.err" | head -3 | tr '\n' '|')"
  else ok; fi
}
# <name> <want: the warning line after `warning:<source>:`, or empty for none> <n warnings in all> <what> <source>
warns() {
  printf '%b' "$5" > "$D/$1.cyr"
  _cc x86_64 "$1"
  n=$(_lines "$D/$1.x86_64.err" warning)
  if [ "$rc" -ne 0 ]; then bad "$4: rc $rc: $(grep '^error' "$D/$1.x86_64.err" | head -1)"
  elif [ -n "$2" ] && ! grep -qxF "warning:<source>:$2" "$D/$1.x86_64.err"; then bad "$4: the warning is missing; got: $(grep '^warning' "$D/$1.x86_64.err" | head -3 | tr '\n' '|')"
  elif [ "$n" -ne "$3" ]; then bad "$4: $n warning lines (want $3): $(grep '^warning' "$D/$1.x86_64.err" | head -3 | tr '\n' '|')"
  else ok; fi
}

H='struct V3 { x: f32; y: f32; z: f32; }\nstruct Q4 { x: f32; y: f32; z: f32; w: f32; }\nstruct Bone { id; parent; length: f32; mass: f32; pos: V3; rot: Q4; }\n'
T='fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n'
AF='the address of a field is not taken - '
PB="'p' is a '*Bone': \`p + n\` steps n records and \`&p\` is the pointer's own address; add"

echo "R. the filed repro, verbatim: compiles, one warning on its correct line, the same output, on every leg"
printf '%s\n' 'include "lib/syscalls.cyr"' 'include "lib/string.cyr"' 'include "lib/alloc.cyr"' 'include "lib/fmt.cyr"' 'include "lib/io.cyr"' > "$D/repro.cyr"
cat >> "$D/repro.cyr" <<'EOF'
struct V3 { x: f32; y: f32; z: f32; }
struct Q4 { x: f32; y: f32; z: f32; w: f32; }
struct Bone { id; parent; length: f32; mass: f32; pos: V3; rot: Q4; }   # 52 bytes; rot.y at byte 40

# Writes rot.y of the bone at p, the way the refusal suggests: `p + offset`.
fn set_rot_y(p: *Bone, bits) {
    store32(p + 40, bits);
    return 0;
}
fn main() {
    alloc_init();
    var bones = alloc(100 * 52);     # a 100-bone skeleton
    var b: *Bone = bones;
    set_rot_y(b, 0x40200000);        # 2.5 into bone 0's rot.y
    fmt_int(load32(bones + 40)); println("  <- bone 0 rot.y bits (want 1075838976)");
    fmt_int(load32(bones + 40 * 52)); println("  <- bone 40's id (byte 2080)");
    return 0;
}
var r = main();
syscall(60, r);
EOF
printf '%s\n' '0  <- bone 0 rot.y bits (want 1075838976)' '1075838976  <- bone 40'"'"'s id (byte 2080)' > "$D/repro.want"
for LEG in $LEGS; do
  _cc "$LEG" repro
  if [ "$rc" -ne 0 ]; then bad "R1 ($LEG): rc $rc: $(grep '^error' "$D/repro.$LEG.err" | head -1)"; continue; fi
  if [ "$(grep -c '^warning' "$D/repro.$LEG.err")" -ne 1 ] || ! grep -qxF 'warning:<source>:18:25: assigning non-pointer to typed pointer' "$D/repro.$LEG.err"; then
    bad "R1 ($LEG): stderr is not exactly D18's warning at 18:25: $(grep '^warning' "$D/repro.$LEG.err" | tr '\n' '|')"
  else ok; fi
  _run "$LEG" repro
  [ "$got" != - ] || continue
  if [ "$got" -ne 0 ] || ! cmp -s "$D/repro.$LEG.out" "$D/repro.want"; then bad "R2 ($LEG): exit $got, output $(tr '\n' '|' < "$D/repro.$LEG.out")"; else ok; fi
done

echo "A. the refusal's advice names its base"
refused a01 "4:32: ${AF}${PB} \`offsetof(Bone, rot)\` to an untyped copy (\`var a = p; a + offsetof(Bone, rot)\`)" "A1: return &p.rot; from a : *Q4 fn, p a *Bone parameter" "${H}fn f(p: *Bone): *Q4 { return &p.rot; }\n${T}"
refused a02 "4:31: ${AF}${PB} \`offsetof(Bone, rot)\` to an untyped copy (\`var a = p; a + offsetof(Bone, rot)\`)" "A2: return &p.rot; from a : Q4 fn (the struct return path)" "${H}fn f(p: *Bone): Q4 { return &p.rot; }\n${T}"
refused a03 "4:54: ${AF}${PB} \`offsetof(Bone, rot.y)\` to an untyped copy (\`var a = p; a + offsetof(Bone, rot.y)\`)" "A3: load32(&p.rot.y), p a *Bone local" "${H}fn f(b): i64 { var p: *Bone = mk(b); return load32(&p.rot.y); }\nfn mk(b): *Bone { return b; }\n${T}"
refused a04 "5:32: ${AF}'GP' is a '*Bone': \`GP + n\` steps n records and \`&GP\` is the pointer's own address; add \`offsetof(Bone, pos.y)\` to an untyped copy (\`var a = GP; a + offsetof(Bone, pos.y)\`)" "A4: load32(&GP.pos.y), GP a *Bone global" "${H}var GP: *Bone = 0;\nfn f(): i64 { return load32(&GP.pos.y); }\n${T}"
refused a05 "4:39: ${AF}${PB} \`offsetof(Bone, pos.y)\` to an untyped copy (\`var a = p; a + offsetof(Bone, pos.y)\`)" "A5: a nested field, load32(&p.pos.y)" "${H}fn f(p: *Bone): i64 { return load32(&p.pos.y); }\n${T}"
refused a06 "4:51: ${AF}'self' is a '*Bone': \`self + n\` steps n records and \`&self\` is the pointer's own address; add \`offsetof(Bone, rot.y)\` to an untyped copy (\`var a = self; a + offsetof(Bone, rot.y)\`)" "A6: &self.rot.y in a method (an untyped self is a *Bone)" "${H}impl Bone { fn rp(self): i64 { return load32(&self.rot.y); } }\n${T}"
refused a07 "4:49: ${AF}'h' is a handle to a 'Bone' and \`&h\` is the handle's own slot; write \`h + offsetof(Bone, rot.y)\`" "A7: load32(&h.rot.y), h a Bone handle local" "${H}fn f(b): i64 { var h: Bone = b; return load32(&h.rot.y); }\n${T}"
refused a08 "5:32: ${AF}'GH' is a handle to a 'Bone' and \`&GH\` is the handle's own slot; write \`GH + offsetof(Bone, rot)\`" "A8: load64(&GH.rot), GH a Bone handle global" "${H}var GH: Bone = 0;\nfn g(): i64 { return load64(&GH.rot); }\n${T}"
refused a09 "4:44: ${AF}write \`&o + offsetof(Bone, rot.y)\`" "A9: load32(&o.rot.y), o a Bone value local" "${H}fn f(): i64 { var o: Bone; return load32(&o.rot.y); }\n${T}"
refused a10 "4:38: ${AF}write \`&q + offsetof(Bone, rot.y)\`" "A10: load32(&q.rot.y), q a by-value Bone parameter (its & is the struct)" "${H}fn f(q: Bone): i64 { return load32(&q.rot.y); }\n${T}"
refused a11 "5:32: ${AF}write \`&GO + offsetof(E, i.y)\`" "A11: load64(&GO.i.y), GO a value global" "struct I { x; y; }\nstruct E { a; i: I; }\nvar GO = E { 1, 2, 3 };\n\nfn f(): i64 { return load64(&GO.i.y); }\n${T}"
FB="${AF}write \`&x + offsetof(T, f)\` for a struct value x, or add \`offsetof(T, f)\` to an untyped copy of a pointer (\`var a = p; a + offsetof(T, f)\`)"
refused a12 "4:32: ${FB}" "A12: the fallback: an untyped base, load64(&u.v)" "struct N { v; nx: *N; }\n\n\nfn f(u): i64 { return load64(&u.v); }\n${T}"
refused a13 "4:36: ${FB}" "A13: the fallback: a hop through a pointer field, load64(&p.nx.v)" "struct N { v; nx: *N; }\n\n\nfn f(p: *N): i64 { return load64(&p.nx.v); }\n${T}"

echo "W. warning (i): a *T stepped and stored into another record's *U"
WI="'*Bone' + n steps n whole records (52 bytes each), stored into a '*Q4' - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)"
refused w01 "4:36: cannot initialise 'q: *Q4' from 'p + 36', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W1: var q: *Q4 = p + 36; (a declaration)" "${H}fn f(p: *Bone): i64 { var q: *Q4 = p + 36; return q; }\n${T}"
refused w02 "4:43: cannot assign 'q: *Q4' from 'p + 36', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W2: q = p + 36; (an assignment to a *Q4 local)" "${H}fn f(p: *Bone): i64 { var q: *Q4 = 0; q = p + 36; return q; }\n${T}"
refused w03 "5:28: cannot assign 'GQ: *Q4' from 'p + 36', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W3: GQ = p + 36; (an assignment to a *Q4 global)" "${H}var GQ: *Q4 = 0;\nfn f(p: *Bone): i64 { GQ = p + 36; return 0; }\n${T}"
refused w04 "5:15: cannot initialise 'GQ: *Q4' from 'GB + 36', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = GB; a + offsetof(Bone, f)\`)" "W4: var GQ: *Q4 = GB + 36; (a declaration-zone global)" "${H}var GB: *Bone = 0;\nvar GQ: *Q4 = GB + 36;\n${T}"
refused w05 "6:15: cannot initialise 'GQ: *Q4' from 'GB + 36', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = GB; a + offsetof(Bone, f)\`)" "W5: var GQ: *Q4 = GB + 36; after the first statement" "${H}var GB: *Bone = 0;\nsyscall(1, 1, \"\", 0);\nvar GQ: *Q4 = GB + 36;\n${T}"
refused w06 "4:73: cannot assign 'z: *Q4' from 'p + 1', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W6: a for step, z = p + 1" "${H}fn f(p: *Bone): i64 { var i = 0; var z: *Q4 = 0; for (i = 0; i < 1; z = p + 1) { i = 1; } return z; }\n${T}"
refused w07 "4:37: cannot initialise 'q: *Q4' from 'p + 36', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W7: (p + 36), parenthesised" "${H}fn f(p: *Bone): i64 { var q: *Q4 = (p + 36); return q; }\n${T}"
refused w08 "4:36: cannot initialise 'q: *Q4' from '36 + p', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W8: 36 + p" "${H}fn f(p: *Bone): i64 { var q: *Q4 = 36 + p; return q; }\n${T}"
refused w09 "4:36: cannot initialise 'q: *Q4' from 'p - 1', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W9: p - 1" "${H}fn f(p: *Bone): i64 { var q: *Q4 = p - 1; return q; }\n${T}"
warns w10 "4:38: '*Bone' + n steps n whole records (52 bytes each), stored into a pointer to 1-byte elements - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" 1 "W10: into a *u8" "${H}fn f(p: *Bone): i64 { var q: *u8 = p + 1; return q; }\n${T}"
warns w11 "4:53: assigning non-pointer to typed pointer" 1 "W11: an untyped copy, var u = p; u + 36: D18's warning alone, as designed" "${H}fn f(p: *Bone): i64 { var u = p; var q: *Q4 = u + 36; return q; }\n${T}"
# The advice copies the operand `_hl_psid` types, not whichever side is one name (the review's find: `p + i` said
# `var a = i;`, and `i +% bs` too, `+%` never checked).
WIN="'*Bone' + n steps n whole records (52 bytes each), stored into a '*Q4' - for a field's address add \`offsetof(Bone, f)\` to an untyped copy"
refused w13 "4:39: cannot initialise 'q: *Q4' from 'p + i', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W13: p + i, an untyped integer name on the right, names p" "${H}fn f(p: *Bone, i): i64 { var q: *Q4 = p + i; return q; }\n${T}"
refused w14 "4:40: cannot initialise 'q: *Q4' from 'i +% bs', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = bs; a + offsetof(Bone, f)\`)" "W14: i +% bs names bs" "${H}fn f(bs: *Bone, i): i64 { var q: *Q4 = i +% bs; return q; }\n${T}"
refused w15 "4:46: cannot assign 'q: *Q4' from 'p + n', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W15: q = p + n; (an assignment) names p" "${H}fn f(p: *Bone, n): i64 { var q: *Q4 = 0; q = p + n; return q; }\n${T}"
refused w16 "4:40: cannot initialise 'q: *Q4' from '(bs) + i', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = bs; a + offsetof(Bone, f)\`)" "W16: (bs) + i names bs" "${H}fn f(bs: *Bone, i): i64 { var q: *Q4 = (bs) + i; return q; }\n${T}"
# A literal 0 step adds nothing: `p + 0` is `p` (W12's unstepped form), as D18 (a) exempts a literal 0 (the review's
# find: both warnings fired on `p + 0`, and warning (ii) on two crossos tests' deliberate `&pb + 0`).
refused w17 "4:36: cannot initialise 'q: *Q4' from 'p + 0', a '*Bone' - a pointer to a different struct type" "W17: p + 0 is p, not stepped: refused with no word of a step" "${H}fn f(p: *Bone): i64 { var q: *Q4 = p + 0; return q; }\n${T}"
refused w18 "4:36: cannot initialise 'q: *Q4' from 'p + 0 + 1', a '*Bone' - a pointer to a different struct type - for a field's address add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" "W18: p + 0 + 1 still steps one record" "${H}fn f(p: *Bone): i64 { var q: *Q4 = p + 0 + 1; return q; }\n${T}"
# Warning (i) is a struct's records stepped (`_hl_psid`): a scalar pointer's step is no record, whatever it is stored
# into (the guide says so since the review: it had read "a `*T` ... of another element size").
warns w19 "" 0 "W19: none on a scalar pointer stepped: a *i32 + 4 into a *Q4, a *i64 + 4 into a *u8" "${H}fn f(p: *i32): i64 { var q: *Q4 = p + 4; return q; }\nfn g(p: *i64): i64 { var q: *u8 = p + 4; return q; }\n${T}"
warns w12 "" 0 "W12: none on a : *Q4 return of an untyped u + 36, &o + 40, a same-struct p + 1 / p - 1, p - q, a same-size *i64" "${H}struct S8 { a; }\nfn rot_at(u): *Q4 { return u + 36; }\nfn g(): i64 { var o: Bone; var a = &o + 40; return a; }\nfn h(p: *Bone, r: *Bone): i64 { var q: *Bone = p + 1; q = p - 1; var d = p - r; return d; }\nfn k(s: *S8): i64 { var w: *i64 = s + 1; return w; }\n${T}"

echo "M. warning (ii): &p + n of a pointer's or a handle's own slot"
WP2="'&p' is the address of the pointer 'p' itself, not of the 'Bone' it points at - \`&p + n\` is n bytes past p's own slot; for a field add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)"
warns m01 "4:37: $WP2" 1 "M1: load32(&p + 40), a *Bone parameter" "${H}fn f(p: *Bone): i64 { return load32(&p + 40); }\n${T}"
warns m02 "4:52: $WP2" 1 "M2: load32(&p + 40), a *Bone local" "${H}fn f(b): i64 { var p: *Bone = mk(b); return load32(&p + 40); }\nfn mk(b): *Bone { return b; }\n${T}"
warns m03 "5:29: '&GP' is the address of the pointer 'GP' itself, not of the 'Bone' it points at - \`&GP + n\` is n bytes past GP's own slot; for a field add \`offsetof(Bone, f)\` to an untyped copy (\`var a = GP; a + offsetof(Bone, f)\`)" 1 "M3: load32(&GP + 40), a *Bone global" "${H}var GP: *Bone = 0;\nfn h(): i64 { return load32(&GP + 40); }\n${T}"
warns m04 "4:47: '&h' is the address of the handle 'h' itself, not of the 'Bone' it holds - \`&h + n\` is n bytes past h's own slot; for a field write \`h + offsetof(Bone, f)\`" 1 "M4: load32(&h + 40), a Bone handle" "${H}fn k(b): i64 { var h: Bone = b; return load32(&h + 40); }\n${T}"
warns m05 "4:42: $WP2" 1 "M5: 40 + &p" "${H}fn n(p: *Bone): i64 { return load32(40 + &p); }\n${T}"
warns m06 "4:38: '&p' is the address of the pointer 'p' itself, not of the 'Bone' it points at - \`&p - n\` is n bytes before p's own slot; for a field add \`offsetof(Bone, f)\` to an untyped copy (\`var a = p; a + offsetof(Bone, f)\`)" 1 "M6: (&p) - 8" "${H}fn n(p: *Bone): i64 { return load32((&p) - 8); }\n${T}"
warns m07 "4:36: '&p' is the address of the pointer 'p' itself, not of what it points at - \`&p + n\` is n bytes past p's own slot; \`p + n\` steps n elements" 1 "M7: load64(&p + 8), a *i64 parameter" "${H}fn n(p: *i64): i64 { return load64(&p + 8); }\n${T}"
warns m09 "" 0 "M9: none on a literal 0 step: &p + 0, 0 + &p, (&p) - 0, &p + (0)" "${H}fn f(p: *Bone): i64 { return load64(&p + 0) + load64(0 + &p) + load64((&p) - 0) + load64(&p + (0)); }\n${T}"
warns m10 "4:37: $WP2" 1 "M10: &p + 0 + 40 is still 40 bytes past the slot" "${H}fn f(p: *Bone): i64 { return load32(&p + 0 + 40); }\n${T}"
warns m08 "" 0 "M8: none on &o + 40 (a value local), &GO + 8 (a value global), &p - &q, load64(&p), an array's &a + 52" "${H}struct I { x; y; }\nvar GO = I { 1, 2 };\nfn m(): i64 { var o: Bone; return load32(&o + 40); }\nfn mg(): i64 { return load64(&GO + 8); }\nfn d(p: *Bone, q: *Bone): i64 { return &p - &q; }\nfn s(p: *Bone): i64 { return load64(&p); }\nfn ar(): i64 { var a: Bone[4]; return &a + 52; }\n${T}"

echo "O. offsetof: refusals by name, the shapes kept"
refused o01 "4:37: unknown field 'nope' on struct 'Bone'" "O1: offsetof(Bone, nope)" "${H}fn f(): i64 { return offsetof(Bone, nope); }\n${T}"
refused o02 "5:34: offsetof: field 'nx' of 'N' is a pointer - a path steps only through inline struct fields, and a pointer's target is not inside the struct" "O2: a *T hop, offsetof(N, nx.v)" "${H}struct N { v; nx: *N; }\nfn f(): i64 { return offsetof(N, nx.v); }\n${T}"
refused o03 "6:34: offsetof: field 's' of 'N' is a pointer - a path steps only through inline struct fields, and a pointer's target is not inside the struct" "O3: a Str hop (a pointer slot), offsetof(N, s.len)" "${H}struct Str { data; len; }\nstruct N { v; s: Str; }\nfn f(): i64 { return offsetof(N, s.len); }\n${T}"
refused o04 "4:37: offsetof: field 'length' of 'Bone' is not a struct - a path steps only through inline struct fields" "O4: a scalar hop, offsetof(Bone, length.x)" "${H}fn f(): i64 { return offsetof(Bone, length.x); }\n${T}"
refused o04b "4:37: offsetof: a path ends at a field and takes no index - element i of an array field is at \`offsetof(T, f) + i * sizeof(E)\`" "O4b: an index, offsetof(Arr, w[1]) (6.7.22: \"expected ')', got '['\")" "struct Arr { a; w: i32[4]; }\n\nvar z = 0;\nfn f(): i64 { return offsetof(Arr, w[1]); }\n${T}"
refused o05 "4:31: offsetof: 'i64' is not a struct or union - offsetof(T, f) takes a struct type and a field path" "O5: a non-struct, offsetof(i64, x)" "${H}fn f(): i64 { return offsetof(i64, x); }\n${T}"
refused o06 "4:31: offsetof: 'u128' is not a struct or union - offsetof(T, f) takes a struct type and a field path" "O6: offsetof(u128, x)" "${H}fn f(): i64 { return offsetof(u128, x); }\n${T}"
refused o07 "4:31: unknown type 'Nope' in offsetof" "O7: an unknown type, offsetof(Nope, x)" "${H}fn f(): i64 { return offsetof(Nope, x); }\n${T}"
refused o08 "4:26: unknown field 'nope' on struct 'Bone'" "O8: in a const" "${H}const K = offsetof(Bone, nope);\n${T}"
refused o09 "4:29: unknown field 'nope' on struct 'Bone'" "O9: in an enum value" "${H}enum E { A = offsetof(Bone, nope), B }\n${T}"
refused o10 "4:27: unknown field 'zz' on struct 'Q4'" "O10: in an array size" "${H}var arr: i64[offsetof(Q4, zz)];\n${T}"
refused o11 "4:15: the value of 'offsetof(..)' is discarded - a statement is an assignment or a call" "O11: offsetof(Bone, rot); as a statement" "${H}fn f(): i64 { offsetof(Bone, rot); return 0; }\n${T}"
refused o12 "5:32: generic 'g' has no i64 (or other scalar) instance: it uses its type parameter as a struct (a '.field' on a T-typed value, \`&x\` of one returned as a struct, or a struct over 8 bytes stored in one or returned through one — directly or in a generic it forwards T to) — pass a struct argument, or name a struct type argument" "O12: offsetof(T, ..) in a generic: its i64 instance is refused at the call" "${H}fn g<T>(): i64 { return offsetof(T, rot.y); }\nfn main(): i64 { return g<i64>(); }\nvar r = main();\nsyscall(60, r);\n"
if grep -qF "  note: <source>:4:25: 'g' takes \`offsetof\` of its type parameter 'T', which names a field of it" "$D/o12.x86_64.err"; then ok; else bad "O12: the note does not name the offsetof line: $(grep note "$D/o12.x86_64.err" | head -1)"; fi
# In sync: the refusal ends its statement in step, so the next statement's own error is reported, and nothing else.
printf '%b' "${H}fn f(): i64 { var a = offsetof(Bone, nope); var b = zzq; return a; }\n${T}" > "$D/o13.cyr"
_cc x86_64 o13
if [ "$rc" -eq 0 ] || [ "$(_lines "$D/o13.x86_64.err" error)" -ne 2 ] || ! grep -q "undefined variable 'zzq'" "$D/o13.x86_64.err"; then
  bad "O13: want 2 errors (the field, then the next statement's undefined name): $(grep '^error' "$D/o13.x86_64.err" | head -3 | tr '\n' '|')"
else ok; fi
_kept() {   # <name> <want exit> <what> <source>
  printf '%b' "$4" > "$D/$1.cyr"
  _cc x86_64 "$1"
  if [ "$rc" -ne 0 ]; then bad "$3: rc $rc: $(grep '^error' "$D/$1.x86_64.err" | head -1)"; return; fi
  if [ "$(_lines "$D/$1.x86_64.err" warning)" -ne 0 ]; then bad "$3: warned: $(grep '^warning' "$D/$1.x86_64.err" | head -1)"; return; fi
  _run x86_64 "$1"
  if [ "$got" -eq "$2" ]; then ok; else bad "$3: exit $got, want $2"; fi
}
_kept k01 47 "O14: the program's own fn offsetof(a, b) and the builtin, side by side" "${H}fn offsetof(a, b): i64 { return a + b; }\nfn main(): i64 { var x = 3; return offsetof(x, 4) + offsetof(Bone, rot.y); }\nvar r = main();\nsyscall(60, r);\n"
_kept k02 45 "O15: var offsetof = 5; a variable of that name" "${H}fn main(): i64 { var offsetof = 5; return offsetof + offsetof(Bone, rot.y); }\nvar r = main();\nsyscall(60, r);\n"
_kept k03 40 "O16: offsetof(T, rot.y) at a struct instance, g<Bone>()" "${H}fn g<T>(): i64 { return offsetof(T, rot.y); }\nfn main(): i64 { return g<Bone>(); }\nvar r = main();\nsyscall(60, r);\n"
_kept k04 8 "O17: GH + offsetof(..) of a handle global steps bytes (the advice A8 gives)" "${H}var GH: Bone = 0;\nfn main(): i64 { return (GH + offsetof(Bone, parent)) - GH; }\nvar r = main();\nsyscall(60, r);\n"
warns k05 "6:6: index 8 is out of range [0, 8) for 'a' (an error under the bounds-checked mode)" 1 "O18: i64[offsetof(Q4, z)] is exactly 8 elements" "${H}fn main(): i64 {\n    var a: i64[offsetof(Q4, z)];\n    a[8] = 1;\n    return 0;\n}\nvar r = main();\nsyscall(60, r);\n"
warns k06 "" 0 "O19: #assert offsetof(Bone, rot.y) == 40 with a message" "${H}#assert offsetof(Bone, rot.y) == 40, \"MSG_OFS_FIELD_PROBE\"\n${T}"
if grep -qF MSG_OFS_FIELD_PROBE "$D/k06.x86_64"; then bad "O19: the #assert's message was emitted into the binary"; else ok; fi

# A path through a field typed by T inside a generic struct's arguments (the review's find: the base read `Box<T>` as
# `Box<i64>`, so `offsetof(Box<T>, v.z)` was refused at the definition even when every call bound a struct). The stub
# at i64 with its note pointing at the T in the list; fine at a struct; a path that never steps past T keeps its base.
G='struct Box<T> { v: T; n; }\nstruct Pair<A, B> { a: A; b: B; }\nstruct In<P> { k; v: P; }\nstruct Out<P> { h: u8; w: In<P>; }\n'
STUBM="generic 'g' has no i64 (or other scalar) instance: it uses its type parameter as a struct (a '.field' on a T-typed value, \`&x\` of one returned as a struct, or a struct over 8 bytes stored in one or returned through one — directly or in a generic it forwards T to) — pass a struct argument, or name a struct type argument"
GM='fn main(): i64 { return g<i64>(); }\nvar r = main();\nsyscall(60, r);\n'
NOTE7="'g' takes \`offsetof\` through a field typed by its type parameter 'T', which names a field of it"
_note7() {   # <name> <want L:C> <what>
  if grep -qxF "  note: <source>:$2: $NOTE7" "$D/$1.x86_64.err"; then ok; else bad "$3: the note does not point at the T in the list: $(grep note "$D/$1.x86_64.err" | head -1)"; fi
}
refused o20 "9:32: $STUBM" "O20: offsetof(Box<T>, v.z) in a generic: its i64 instance is refused at the call" "${H}${G}fn g<T>(): i64 { return offsetof(Box<T>, v.z); }\n${GM}"
_note7 o20 8:38 "O20"
refused o21 "9:32: $STUBM" "O21: offsetof(Box<Box<T>>, v.v.z), a nested argument" "${H}${G}fn g<T>(): i64 { return offsetof(Box<Box<T>>, v.v.z); }\n${GM}"
_note7 o21 8:42 "O21"
refused o22 "9:32: $STUBM" "O22: offsetof(Out<T>, w.v.z), through Out's field w: In<P>" "${H}${G}fn g<T>(): i64 { return offsetof(Out<T>, w.v.z); }\n${GM}"
_note7 o22 8:38 "O22"
refused o23 "9:32: $STUBM" "O23: offsetof(Pair<i64, T>, b.z), T in the second slot" "${H}${G}fn g<T>(): i64 { return offsetof(Pair<i64, T>, b.z); }\n${GM}"
_kept k07 8 "O24: offsetof(Box<T>, v.z) at g<Q4>() is 8" "${H}${G}fn g<T>(): i64 { return offsetof(Box<T>, v.z); }\nfn main(): i64 { return g<Q4>(); }\nvar r = main();\nsyscall(60, r);\n"
_kept k08 96 "O25: offsetof(Box<T>, n) and offsetof(Pair<T, Q4>, b.z) keep their i64 instances (8, 16)" "${H}${G}fn g<T>(): i64 { return offsetof(Box<T>, n); }\nfn h<T>(): i64 { return offsetof(Pair<T, Q4>, b.z); }\nfn main(): i64 { return g<i64>() * 10 + h<i64>(); }\nvar r = main();\nsyscall(60, r);\n"

floor=$((80 - ${GATE_SKIPS:-0}))   # the run of one program on each leg
if [ "$rows" -lt "$floor" ]; then bad "the gate ran $rows rows (floor $floor): a row set went missing"; fi
if [ "$fails" -ne 0 ]; then echo "FAIL: $NAME — $fails of $rows row(s) red"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $NAME — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME — $rows rows: the filed repro verbatim (one warning, the same output, on $LEGS); the refusal's advice per base (a *T parameter / local / global / self, a handle local / global, a nested field, both return paths, a value local / parameter / global, the fallback); warning (i) at every D18 site and spelling, the advice naming the *T operand, none on the correct forms (a literal 0 step, a scalar pointer's step); warning (ii) on a *T, a handle, n + &p, a *i64, none on a value / a distance / an array / a literal 0 step; offsetof's refusals by name in each context, in sync, a stub at i64 (offsetof(T, ..) and a path through G<T>'s T-typed field), the program's own offsetof kept"
