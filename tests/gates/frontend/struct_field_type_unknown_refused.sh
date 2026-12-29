#!/bin/sh
# struct_field_type_unknown_refused.sh — 6.6.10: a struct / union field type that names nothing
# is refused BY NAME, and a struct used as a field type above its declaration is refused with
# "declare it before".
#
# ⛔ WHY. The field ladder's last arm was `ADDFIELDTYPED(.., FINDSTRUCT(name))`, and FINDSTRUCT
# answers 0 — the i64 encoding — for a name it does not know. So `struct T { a: Nonexist; }`
# compiled (sizeof 8), and `struct A { b: B; x; }` declared above `struct B { p; q; }` gave A a
# 16-byte layout where the same text below B gives 24: `a.b` loaded 8 bytes of a 16-byte field,
# silently. The same arm swallowed `Vec<Nonexist>` elements, and the prefix-only scalar test
# registered `v: i16v8` as a 2-byte i16 field.
#
#   A  unknown struct field type               -> refused, names the type and the field
#   B  unknown union field type                -> refused by name
#   C  a struct declared BELOW its field use   -> "declare it before 'A'" (struct and union)
#   C3 (6.7.13) a bare `Vec` field whose own `struct Vec` / `union Vec` is declared BELOW it -> C's
#      refusal (it was silently the 8-byte handle; D10 (b)); above it the struct, none the handle
#   D  Vec<Unknown> element                    -> refused by name
#   E  i16v8 / f64v2 as a field type           -> refused as a vector type
#   F  `i8x` (a scalar-name prefix)            -> refused by name
#   G  two bad fields in two structs           -> BOTH reported
#   H  control: every accepted spelling builds, with its documented width — i8..i64,
#      u8/u16/u32/u64 (1 / 2 / 4 / 8 since 6.7.10; 8 each before), f32 (4; 8 before), f64,
#      cstring, Result/Option/Tagged, an enum
#      declared above or below, a generic's own `T` (default and CYRIUS_MONOMORPH=0),
#      Vec / Vec<i32> / Vec<P>, a struct declared above
#   I  `s: Str` without lib/str.cyr is refused; with it, the field builds (8 bytes)
#   J  a struct / union naming ITSELF as a field type -> refused by name (the compiler SIGSEGV'd:
#      STRUCTSZ recursed through the field forever); Vec<Self> still builds
#   K  (the field-copy side, same release) a struct of a DIFFERENT type assigned into a
#      struct-typed field — from a name, a call or another field — is refused by name (it stored
#      one word, silently); a struct-valued call into a field at top level is refused (no frame)
#   V  (6.7.11) a `Vec<T>` ANNOTATION reads its T as the D field form does (the user's decision (a),
#      2026-10-13; issues/archived/2026-10-09-vec-annotation-type-argument-unchecked.md). Through 6.7.10 a local,
#      a global, a parameter, `*Vec<T>` and `sizeof(Vec<T>)` skipped the `<..>` unread, so every row here
#      compiled. V1 the filed repro VERBATIM: its four annotations, each refused once (and nothing
#      else); V2 an unknown name and V3 a token that is no type (`1 + 2`) in each position — a local, both
#      global zones, a parameter called above its definition, a `*Vec` local / parameter / declaration-zone
#      global / struct field / return, a `**Vec` parameter, a `*fn(Vec<..>)` parameter, `Vec<Vec<..>>`,
#      `sizeof`, a generic fn's local over its base and two instances — exactly one error naming the
#      variable or parameter; V4 the rest of the vocabulary: a second argument, a trailing operator, a
#      vector, a slice, u128, a prefix-only name (its note), a struct declared below a zone global, two bad
#      elements in one fn (both reported), a pointer element `Vec<*Pt>` (V4i, review); V5 what keeps compiling: tests/tcyr/crossos/
#      vec_annotation_element.tcyr (every accepted element in every position; the crossos leg runs it on
#      every fork), a generic fn's `Vec<T>` by default and under CYRIUS_MONOMORPH=0, `Vec<dyn Show>` gives
#      the dyn refusal alone, a program's own `struct Vec` is that struct; V6 CYRIUS_MONOMORPH=0 refuses as
#      well; V7 the forks — the repro through the aarch64 and cx compilers built from this tree and the PE
#      target: the same four errors
#   VP (6.7.14) EVERY OTHER `Vec<..>` POSITION READS ITS T (the user's D4 (a), 2026-10-16), and VQ A VEC ELEMENT'S
#      OWN `<..>` IS READ (D5 (a)) — issues/archived/2026-10-14-vec-type-argument-unread-outside-annotations.md. A field's nested
#      `Vec<Vec<..>>`, a trait member's parameter, a multi-value element, `Box<Vec<..>>` and `idv<Vec<..>>(c)` skipped
#      the `<..>` unread, and so did a Vec element's own list (`Vec<Box<nosuch>>`, a field's `Vec<Box<(i64, i64)>>`):
#      the filed repro compiled and exited 3. VP0 the filed repro VERBATIM: its seven positions, each refused once
#      (and nothing else); VP V2 / V3 rows for each D4 position (also a union field, `sizeof(Box<Vec<..>>)`, a
#      generic's local over three instances); VQ2-VQ4 an unknown name, `1 + 2` and a tuple as a generic element's
#      argument in a local, a field, a parameter, `Vec<Vec<Box<..>>>`, `Vec<Box<Box<..>>>`, a generic's local over
#      three instances (once), VQ5 a nested list's second argument; VPK what keeps compiling and runs (the fields'
#      layout: the element's list is read, nothing is minted mid-definition); VP7 the forks (aarch64, cx, PE)
#
# Mutations: make `_refuse_field_type` return without reporting -> A-G RED (rc 0). Drop the
# `_declared_later` arm -> C RED (refused as "unknown"). `_bare_vec_field` without its refusal (6.7.13) ->
# C3's four refusal rows and the vb-vq row RED (vb prints 16, vu 8: built; measured). Drop `_field_scalar_width` from the
# ladders -> E (i16v8) and F RED (rc 0). Drop the latch clear -> G RED (one error). Drop the
# `fsid == si + 1` arm in `_add_named_field` -> J RED (compiler rc 139); `_bare_vec_field`'s (6.7.13) -> j4 / j5 RED. Make `_fsc_src`
# (parse/decl/field.cyr) return 0 -> K RED (rc 0).
# V (6.7.11; each a one-edit copy of the tree, its compiler built by the fixed one, this gate run from that copy
# with CYCC= it, 2026-10-14; each measured):
#   MV1 `_vec_ann_chk` returning at once -> every V1-V4, V6 and V7 row RED (each builds); V5 green
#   MV2 `_vec_ann_list` without its nested-`Vec` arm -> V2 nest, V3 nest
#   MV3 `_param_type_step` without its check -> V1, V2 / V3 par and ppar, V4b, V7 (the forks' parameter)
#   MV4 `_pty_name` without its check -> V2 / V3 pppar and cb
#   MV5 `_vec_elem_ok` answering 1 -> V1, every V2, V4c, V4f, V4h, V6, V7
#   MV6 `_vec_tok_err` silent -> V1, every V3, V4a, V4b, V4e, V4i (review), V7
#   MV7 `_gen_ann_sid` without its check -> V1, V2 / V3 loc, gz, gp, nest, szof and gen, V4a, V4c-V4h, V6, V7
#   MV8 `_vec_ann_vn` answering -1 (the message drops the name) -> V1, V2 / V3 loc, gz, gp, nest and gen, V4a,
#       V4c, V4e, V4f, V4h, V6, V7
# VP / VQ (6.7.14; each a one-edit copy of the tree, its 2-stage mutant cycc, this gate run from it with CYCC= it,
# 2026-10-16; each measured):
#   MVP1 `_targ_vec` returning at once -> VP0, V2 / V3 targ, call, tsz, tgen, VP7 PE
#   MVP2 `_trs_type` without its check -> VP0, V2 / V3 trp, VP7 PE
#   MVP3 `_mret_elem` without its check -> VP0, V2 / V3 mret, VP7 PE
#   MVP4 `_vec_el_args` returning at once -> VP0, V2 / V3 fnest and unest, every VQ2-VQ4, VQ5, VP7 PE
#   MVP6 `_ta_chk_ok` answering 1 (no per-token latch under the check) -> VQ2 gen (three lines)
#   MVP7 `_type_arg_leaf` without the check's type-parameter arm -> VPK (`v: Vec<Box<T>>` refused "unknown type 'T'")
#   MVP5 `_parse_one_type_arg` instantiating under the check -> GREEN: no shape measured shows the instance a read would
#        mint (VPK's layouts and a minted `Box$Pt`'s are unchanged); the guard keeps the check read-only, as the
#        field form's comment requires. (VP7 aarch64 / cx build their compilers from this tree, as V7 does.)
# mutant: minted_inside_itself src/frontend/parse/fn/generic.cyr _instantiate_generic_struct "    if (load8(_gsi_b + base_si) == 1) { return 0; }\n" => "" -> "J: ... with rc"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: struct_field_type_unknown_refused: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: struct_field_type_unknown_refused: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT"
fails=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }
build() { rc=0; "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$?; }
refused() { # <name> <message fragment> <what>
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif ! grep -q "$2" "$T/$1.err"; then
        bad "$3: refused, but not as expected: $(grep '^error' "$T/$1.err" | head -1)"
    else ok "$3: refused"; fi
}
exits() {   # <name> <want> <what>
    build "$1"
    if [ "$rc" -ne 0 ]; then bad "$3: rc $rc: $(grep '^error' "$T/$1.err" | head -1)"; return; fi
    chmod +x "$T/$1.bin"; got=0; "$T/$1.bin" || got=$?
    if [ "$got" -eq "$2" ]; then ok "$3: exit $got"; else bad "$3: exit $got, want $2"; fi
}

printf 'struct T { a: Nonexist; x; }\nsyscall(60, sizeof(T));\n' > "$T/a.cyr"
refused a "unknown type 'Nonexist' for struct field 'a'" "A: unknown struct field type"
printf 'union V { a: Nope; b; }\nsyscall(60, sizeof(V));\n' > "$T/b.cyr"
refused b "unknown type 'Nope' for struct field 'a'" "B: unknown union field type"

printf 'struct A { b: B; x: i64; }\nstruct B { p; q; }\nfn main(): i64 { var a: A; a.x = 1; return sizeof(A); }\nsyscall(60, main());\n' > "$T/c1.cyr"
refused c1 "struct field type 'B' is declared after its use; declare it before 'A'" "C: a struct field type declared below"
printf 'union A { b: B; x: i64; }\nunion B { p; q; }\nsyscall(60, sizeof(A));\n' > "$T/c2.cyr"
refused c2 "struct field type 'B' is declared after its use; declare it before 'A'" "C: a union field type declared below"

# C3 (6.7.13, D10 (b), the user 2026-10-15; issues/archived/2026-10-14-bare-vec-field-layout-depends-on-declaration-order.md):
# a bare `Vec` field follows C's rule. With the file's own `struct Vec` / `union Vec` declared BELOW
# the field it was silently lib's 8-byte handle (16 B for the filed Ray, 48 B with the same struct Vec
# above it); it is refused with C's words — one error per field, no binary. Declared above it is
# that struct; with no Vec of the file's own, the handle. The filed script's three files verbatim.
PZ='fn pz(n): i64 { var d[24]; var i = 22; store8(&d + 23, 10); if (n == 0) { store8(&d + i, 48); i = i - 1; } while (n > 0) { store8(&d + i, 48 + n % 10); n = n / 10; i = i - 1; } syscall(1, 1, &d + i + 1, 23 - i); return 0; }'
printf '%s\n' 'struct Vec { x; y; z; }' 'struct Ray { o: Vec; d: Vec; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/va.cyr"
printf '%s\n' 'struct Ray { o: Vec; d: Vec; }' 'struct Vec { x; y; z; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vb.cyr"
printf '%s\n' 'struct Ray { o: Q; d: Q; }' 'struct Q { x; y; z; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vq.cyr"
printf '%s\n' 'struct Ray { o: Vec; d: Vec; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vn.cyr"
printf '%s\n' 'union Ray { o: Vec; d: Vec; }' 'struct Vec { x; y; z; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vu.cyr"
printf '%s\n' 'struct Vec { x; y; z; }' 'union Ray { o: Vec; d: Vec; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vua.cyr"
printf '%s\n' 'union Ray { o: Vec; d: Vec; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vun.cyr"
printf '%s\n' 'struct Ray { o: Vec; n; }' 'union Vec { x; y; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vbu.cyr"
printf '%s\n' 'struct W<T> { o: Vec; d: T; }' 'struct Vec { x; y; z; }' "$PZ" 'pz(sizeof(W<i64>));' 'syscall(60, 0);' > "$T/vbg.cyr"
printf '%s\n' 'struct Ray { o: Vec; d: Vec<i64>; }' 'enum Vec { VA; }' "$PZ" 'pz(sizeof(Ray));' 'syscall(60, 0);' > "$T/vnf.cyr"
prints() {   # <name> <want> <what>: builds, prints <want>, exits 0
    build "$1"
    if [ "$rc" -ne 0 ]; then bad "$3: rc $rc: $(grep '^error' "$T/$1.err" | head -1)"; return; fi
    chmod +x "$T/$1.bin"; got=0; out=$("$T/$1.bin") || got=$?
    if [ "$got" -eq 0 ] && [ "$out" = "$2" ]; then ok "$3: prints $out"; else bad "$3: prints '$out' exit $got, want $2"; fi
}
vbelow() {   # <name> <struct name> <errors> <what>: refused by name, <errors> error lines, no binary
    build "$1"
    n=$(grep -c '^error' "$T/$1.err")
    m=$(grep -c "^error:.*struct field type 'Vec' is declared after its use; declare it before '$2'" "$T/$1.err")
    if [ "$rc" -ne 0 ] && [ "$n" -eq "$3" ] && [ "$m" -eq "$3" ] && [ ! -s "$T/$1.bin" ]; then ok "$4: refused by name ($n error(s)), no binary"
    else bad "$4: rc $rc, $n error(s) ($m by name), binary $(wc -c < "$T/$1.bin") B: $(grep '^error' "$T/$1.err" | head -1)"; fi
}
prints va 48 "C3: the filed va (struct Vec above Ray): two 24 B fields"
vbelow vb Ray 2 "C3: the filed vb (struct Vec below Ray; it printed 16)"
refused vq "struct field type 'Q' is declared after its use; declare it before 'Ray'" "C3: the filed vq (any other name below) unchanged"
if [ "$(grep -c '^error' "$T/vq.err")" -eq "$(grep -c '^error' "$T/vb.err")" ]; then ok "C3: vb and vq report alike (one error per field)"
else bad "C3: vb $(grep -c '^error' "$T/vb.err") error(s), vq $(grep -c '^error' "$T/vq.err")"; fi
prints vn 16 "C3: no struct Vec of the file's own: two 8 B handles"
vbelow vu Ray 2 "C3: a union's bare Vec, struct Vec below (it printed 8)"
prints vua 24 "C3: a union's bare Vec, struct Vec above: the 24 B struct"
prints vun 8 "C3: a union's bare Vec, no Vec of the file's own: the 8 B handle"
vbelow vbu Ray 1 "C3: a \`union Vec\` declared below a struct's bare Vec"
vbelow vbg W 1 "C3: a generic struct's bare Vec, struct Vec below"
prints vnf 16 "C3: an enum Vec below is no struct Vec: the handle"

printf 'struct X { v: Vec<Nope>; }\nsyscall(60, sizeof(X));\n' > "$T/d.cyr"
refused d "unknown type 'Nope' for struct field 'v'" "D: Vec<unknown> element"

for v in i16v8 f64v2; do
    printf 'struct W { v: %s; }\nsyscall(60, sizeof(W));\n' "$v" > "$T/e_$v.cyr"
    refused "e_$v" "vector type '$v' cannot be a struct field type" "E: '$v' as a field type"
done

printf 'struct Z { a: i8x; }\nsyscall(60, sizeof(Z));\n' > "$T/f.cyr"
refused f "unknown type 'i8x' for struct field 'a'" "F: a scalar-name prefix"

printf 'struct T1 { a: Nope1; }\nstruct T2 { b: Nope2; }\nsyscall(60, 0);\n' > "$T/g.cyr"
build g
n=$(grep -c "^error" "$T/g.err")
if [ "$rc" -eq 0 ]; then bad "G: two bad fields: BUILT (rc 0)"
elif [ "$n" -ne 2 ] || ! grep -q "'Nope2'" "$T/g.err"; then bad "G: two bad fields: $n error(s) reported, want 2"
else ok "G: two bad fields: both reported"; fi

cat > "$T/h.cyr" <<'EOF'
enum Color { RED; GREEN; }
struct P { x; y; }
struct Y { a: i8; b: i16; c: i32; d: i64; e: u8; f: u16; g: u32; h: u64; }
struct Z { f: f32; d: f64; s: cstring; r: Result; o: Option; t: Tagged; c: Color; l: Late; }
struct Box<T> { v: T; n; }
struct V { a: Vec; b: Vec<i32>; c: Vec<P>; p: P; }
enum Late { A; B; }
syscall(60, sizeof(Y) + sizeof(Z) + sizeof(Box) + sizeof(V));
EOF
exits h 146 "H: control: every accepted spelling (30 + 60 + 16 + 40: u8..u32 and f32 are their widths)"
cp "$T/h.cyr" "$T/h0.cyr"
rc=0; CYRIUS_MONOMORPH=0 "$CC" < "$T/h0.cyr" > "$T/h0.bin" 2> "$T/h0.err" || rc=$?
if [ "$rc" -ne 0 ]; then bad "H: control under CYRIUS_MONOMORPH=0: rc $rc: $(grep '^error' "$T/h0.err" | head -1)"
else ok "H: control under CYRIUS_MONOMORPH=0 builds (own T accepted)"; fi

printf 'struct S1 { s: Str; n; }\nsyscall(60, sizeof(S1));\n' > "$T/i1.cyr"
refused i1 "unknown type 'Str' for struct field 's'" "I: Str without lib/str.cyr"
printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/string.cyr"\ninclude "lib/str.cyr"\nstruct S1 { s: Str; n; }\nsyscall(60, sizeof(S1));\n' > "$T/i2.cyr"
exits i2 16 "I: Str with lib/str.cyr (an 8-byte pointer slot)"

printf 'struct Node { next: Node; val; }\nsyscall(60, sizeof(Node));\n' > "$T/j1.cyr"
refused j1 "field 'next' makes a struct contain itself: 'Node'" "J: a struct containing itself"
printf 'union UN { next: UN; val; }\nsyscall(60, sizeof(UN));\n' > "$T/j2.cyr"
refused j2 "field 'next' makes a struct contain itself: 'UN'" "J: a union containing itself"
# 6.7.13: a bare `Vec` field of the file's own `struct Vec` / `union Vec` (its own arm, `_bare_vec_field`)
# SIGSEGV'd the compiler (rc 139) the same way
printf 'struct Vec { x; v: Vec; }\nsyscall(60, sizeof(Vec));\n' > "$T/j4.cyr"
refused j4 "field 'v' makes a struct contain itself: 'Vec'" "J: a struct Vec containing a bare Vec"
printf 'union Vec { x; v: Vec; }\nsyscall(60, sizeof(Vec));\n' > "$T/j5.cyr"
refused j5 "field 'v' makes a struct contain itself: 'Vec'" "J: a union Vec containing a bare Vec"
printf 'struct Tree { kids: Vec<Tree>; val; }\nsyscall(60, sizeof(Tree));\n' > "$T/j3.cyr"
exits j3 16 "J: Vec<Self> (a handle) still builds"

K='struct Pt { x; y; }\nstruct Big { a; b; c; }\nstruct Box { v: Pt; n; }\nstruct BB { k; w: Big; }\nfn mkbig(a): Big { var p: Big; p.a = a; p.b = a; p.c = a; return p; }\n'
printf "$K"'fn f(): i64 { var g: Big; g.a = 1; var b: Box; b.v = g; return b.n; }\nsyscall(60, f());\n' > "$T/k1.cyr"
refused k1 "cannot copy 'g' into a struct field of a different struct type: 'v'" "K: a different struct type (a name) into a field"
printf "$K"'fn f(): i64 { var b: Box; b.v = mkbig(1); return b.n; }\nsyscall(60, f());\n' > "$T/k2.cyr"
refused k2 "cannot copy 'mkbig' into a struct field of a different struct type: 'v'" "K: a different struct type (a call) into a field"
printf "$K"'fn f(): i64 { var q: BB; q.k = 0; var b: Box; b.v = q.w; return b.n; }\nsyscall(60, f());\n' > "$T/k3.cyr"
refused k3 "cannot copy 'w' into a struct field of a different struct type: 'v'" "K: a different struct type (a field) into a field"
printf "$K"'fn mkpt(a): Pt { var p: Pt; p.x = a; p.y = a; return p; }\nvar GB = Box { 0, 0, 0 };\nGB.v = mkpt(1);\nsyscall(60, GB.v.y);\n' > "$T/k4.cyr"
refused k4 "'mkpt' returns a struct by value, and a struct result needs storage" "K: a struct-valued call into a field at top level"

# ── V (6.7.11): a `Vec<T>` annotation reads its T ──────────────────────────────────────────────────
refused1() {   # <name> <fragment> <what>: refused, exactly one error line, holding the fragment
    build "$1"
    n=$(grep -c '^error' "$T/$1.err")
    if [ "$rc" -eq 0 ]; then bad "$3: BUILT (rc 0)"
    elif ! grep '^error' "$T/$1.err" | grep -qF "$2"; then bad "$3: refused, but not as expected: $(grep '^error' "$T/$1.err" | head -1)"
    elif [ "$n" -ne 1 ]; then bad "$3: $n error lines (want 1): $(grep '^error' "$T/$1.err" | head -2 | tr '\n' '|')"
    else ok "$3: refused once"; fi
}
# J (6.8.6): two generic structs that hold each other, used at a type: the error, and then SIGSEGV (rc 139), an instance of the
# one inside the other for ever; the second shape's names grow
printf 'struct S { a; b; }\nstruct A<T> { v: B<T>; }\nstruct B<T> { w: A<T>; }\nfn main(): i64 { var g: A<S>; return 0; }\nsyscall(60, main());\n' > "$T/j6.cyr"
refused1 j6 "struct field type 'B' is declared after its use; declare it before 'A'" "J: two generic structs that hold each other"
[ "$rc" -eq 1 ] && ok "J: ... with rc 1" || bad "J: ... with rc $rc"
printf 'struct S { a; b; }\nstruct A<T> { v: B<B<T>>; }\nstruct B<T> { w: A<T>; }\nfn main(): i64 { var g: A<S>; return 0; }\nsyscall(60, main());\n' > "$T/j7.cyr"
refused1 j7 "struct field type 'B' is declared after its use; declare it before 'A'" "J: ... through a longer name each time"
[ "$rc" -eq 1 ] && ok "J: ... with rc 1" || bad "J: ... with rc $rc"
repro4() {   # <name> <what>: the filed repro's four refusals, at their places, and nothing else
    n=$(grep -c '^error' "$T/$1.err")
    a=$(grep -c "^error:<source>:11:13: a tuple type cannot be a Vec element" "$T/$1.err")
    b=$(grep -c "^error:<source>:14:16: unknown type 'nosuchtype' as the Vec element of 'v'" "$T/$1.err")
    c=$(grep -c "^error:<source>:15:16: expected a Vec element type for 'w', got number 1" "$T/$1.err")
    d=$(grep -c "^error:<source>:16:16: a tuple type cannot be a Vec element" "$T/$1.err")
    if [ "$rc" -ne 0 ] && [ "$n" -eq 4 ] && [ "$a$b$c$d" = "1111" ]; then ok "$2: the four annotations refused, once each"
    else bad "$2: rc $rc, $n error lines ($a$b$c$d): $(grep '^error' "$T/$1.err" | head -4 | tr '\n' '|')"; fi
}
VR="$ROOT/docs/development/issues/repros/2026-10-09-vec-annotation-type-argument-unchecked.cyr"
if [ -f "$VR" ]; then cp "$VR" "$T/v1.cyr"; build v1; repro4 v1 "V1: the filed repro verbatim (it compiled and exited 1)"
else bad "V1: $VR missing"; fi
# vpos <id> <var or -> <what> <source, %s the element>: V2 (an unknown name) and V3 (`1 + 2`) at one position
vpos() {
    printf "$4" "nosuch" > "$T/v2_$1.cyr"
    printf "$4" "1 + 2" > "$T/v3_$1.cyr"
    if [ "$2" = "-" ]; then
        refused1 "v2_$1" "unknown type 'nosuch' as a Vec element" "V2 $1: $3, an unknown name"
        refused1 "v3_$1" "expected a Vec element type, got number 1" "V3 $1: $3, \`1 + 2\`"
    else
        refused1 "v2_$1" "unknown type 'nosuch' as the Vec element of '$2'" "V2 $1: $3, an unknown name"
        refused1 "v3_$1" "expected a Vec element type for '$2', got number 1" "V3 $1: $3, \`1 + 2\`"
    fi
}
vpos loc v "a local" 'fn f(): i64 {\n    var v: Vec<%s> = 0;\n    return 3;\n}\nsyscall(60, f());\n'
vpos gz G "a declaration-zone global" 'var G: Vec<%s> = 0;\nfn f(): i64 { return G; }\nsyscall(60, f());\n'
vpos gp G "a global after the first statement" 'fn f(): i64 { return 3; }\nf();\nvar G: Vec<%s> = 0;\nsyscall(60, G);\n'
vpos par v "a parameter, called above its definition" 'fn f(): i64 { return g(0, 3); }\nfn g(v: Vec<%s>, b): i64 { return b; }\nsyscall(60, f());\n'
vpos ploc p "a \`*Vec\` local" 'fn f(): i64 {\n    var b = 0;\n    var p: *Vec<%s> = &b;\n    return 3;\n}\nsyscall(60, f());\n'
vpos ppar p "a \`*Vec\` parameter" 'fn g(p: *Vec<%s>): i64 { return 1; }\nsyscall(60, g(0));\n'
vpos pgz G "a \`*Vec\` declaration-zone global" 'var G: *Vec<%s> = 0;\nsyscall(60, 0);\n'
vpos pfld p "a \`*Vec\` struct field" 'struct H { p: *Vec<%s>; n; }\nfn f(): i64 { var h: H; h.n = 3; return h.n; }\nsyscall(60, f());\n'
vpos pret - "a \`*Vec\` return" 'fn g(): *Vec<%s> { return 0; }\nsyscall(60, 0);\n'
vpos pppar p "a \`**Vec\` parameter" 'fn g(p: **Vec<%s>): i64 { return 1; }\nsyscall(60, g(0));\n'
vpos cb cb "a \`*fn(Vec<..>): i64\` parameter" 'fn g(cb: *fn(Vec<%s>): i64): i64 { return 1; }\nsyscall(60, g(0));\n'
vpos nest v "\`Vec<Vec<..>>\`" 'fn f(): i64 {\n    var v: Vec<Vec<%s>> = 0;\n    return 3;\n}\nsyscall(60, f());\n'
vpos szof - "\`sizeof(Vec<..>)\`" 'fn f(): i64 { return sizeof(Vec<%s>); }\nsyscall(60, f());\n'
vpos gen v "a generic fn's local, at i64, a struct and i64 again (once)" 'struct Pt { x; y; }\nfn g<T>(x: T): i64 {\n    var v: Vec<%s> = 0;\n    return 1;\n}\nfn f(): i64 { var p: Pt; return g(1) + g(p) + g(2); }\nsyscall(60, f());\n'
printf 'fn f(): i64 {\n    var v: Vec<i64, i64> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4a.cyr"
refused1 v4a "expected '>' after the Vec element type for 'v', got ','" "V4a: a second argument \`Vec<i64, i64>\`"
printf 'fn g(v: Vec<i64 + 2>): i64 { return 1; }\nsyscall(60, g(0));\n' > "$T/v4b.cyr"
refused1 v4b "expected '>' after the Vec element type for 'v', got '+'" "V4b: \`Vec<i64 + 2>\`"
printf 'fn f(): i64 {\n    var v: Vec<f64v2> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4c.cyr"
refused1 v4c "vector type 'f64v2' cannot be the Vec element of 'v'" "V4c: a vector element (the field form's E)"
printf 'fn f(): i64 {\n    var v: Vec<[u8]> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4d.cyr"
refused1 v4d "a slice cannot be a Vec element (6.7.8: slices are fn-locals)" "V4d: a slice element"
printf 'fn f(): i64 {\n    var v: Vec<u128> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4e.cyr"
refused1 v4e "expected a Vec element type for 'v', got u128" "V4e: u128 (the field form refuses it too)"
printf 'fn f(): i64 {\n    var v: Vec<i8x> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4f.cyr"
refused1 v4f "unknown type 'i8x' as the Vec element of 'v'" "V4f: a scalar-name prefix"
if grep -qF "'i8x' is not 'i8' - a type name must match whole" "$T/v4f.err"; then ok "V4f: and its prefix note"; else bad "V4f: no prefix note"; fi
printf 'var G: Vec<Later> = 0;\nstruct Later { a; }\nsyscall(60, load64(&G) + 5);\n' > "$T/v4g.cyr"
exits v4g 5 "V4g: a declaration-zone global's element declared below (as \`var G: Later\`; 6.8.4, D8)"
printf 'fn f(): i64 {\n    var a: Vec<nope1> = 0;\n    var b: Vec<nope2> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4h.cyr"
build v4h
n=$(grep -c "^error" "$T/v4h.err")
if [ "$rc" -ne 0 ] && [ "$n" -eq 2 ] && grep -q "'nope2' as the Vec element of 'b'" "$T/v4h.err"; then ok "V4h: two bad elements in one fn: both reported"
else bad "V4h: rc $rc, $n error(s), want both"; fi
# V4i (6.7.11 review): a pointer element is refused as the field form refuses it — it compiled through
# 6.7.10 and is in the migration note.
printf 'struct Pt { x; y; }\nfn f(): i64 {\n    var v: Vec<*Pt> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v4i.cyr"
refused1 v4i "expected a Vec element type for 'v', got '*'" "V4i: a pointer element \`Vec<*Pt>\`"
cp "$ROOT/tests/tcyr/crossos/vec_annotation_element.tcyr" "$T/v5a.cyr"
build v5a
if [ "$rc" -ne 0 ]; then bad "V5a: vec_annotation_element.tcyr: rc $rc: $(grep '^error' "$T/v5a.err" | head -1)"
else
    chmod +x "$T/v5a.bin"; got=0; "$T/v5a.bin" > "$T/v5a.out" 2>&1 || got=$?
    want=$(grep -c 'assert_eq(' "$ROOT/tests/tcyr/crossos/vec_annotation_element.tcyr")
    if [ "$got" -eq 0 ] && grep -q "^$want passed, 0 failed" "$T/v5a.out"; then ok "V5a: vec_annotation_element.tcyr: $want passed (every accepted element, every position)"
    else bad "V5a: exit $got: $(tail -1 "$T/v5a.out")"; fi
fi
# V5b: by default and under CYRIUS_MONOMORPH=0 (which has no explicit `g<T>(..)` call, so not the tcyr): a type
# parameter in scope, the accepted elements, a struct declared below the fn
cat > "$T/v5b.cyr" <<'VEOF'
include "lib/vec.cyr"
struct Box<T> { v: T; }
struct Pt { x; y; }
enum Col { R, G }
var GZ: Vec<Pt> = 0;
fn g<T>(v: Vec<T>): i64 { var w: Vec<T> = v; var pw: *Vec<T> = &w; return vec_len(w); }
fn h(v: Vec<Box<i64>>, u: *Vec<i64>, q: **Vec<Pt>, cb: *fn(Vec<i64>): i64): i64 { return vec_len(v); }
fn main(): i64 {
    var v: Vec<i64> = vec_new(); var b: Vec<Box<i64>> = vec_new(); vec_push(v, 1);
    var c: Vec<Col> = 0; var n: Vec<Vec<Box<i64>>> = 0; var l: Vec<Later> = 0;
    return g(v) + h(b, &v, 0, 0) + sizeof(Vec<i64>) + sizeof(Vec<Vec<Pt>>);
}
struct Later { a; }
syscall(60, main());
VEOF
for mm in 1 0; do
    rc=0; CYRIUS_MONOMORPH=$mm "$CC" < "$T/v5b.cyr" > "$T/v5b$mm.bin" 2> "$T/v5b$mm.err" || rc=$?
    if [ "$rc" -ne 0 ]; then bad "V5b: CYRIUS_MONOMORPH=$mm: rc $rc: $(grep '^error' "$T/v5b$mm.err" | head -1)"; continue; fi
    chmod +x "$T/v5b$mm.bin"; got=0; "$T/v5b$mm.bin" || got=$?
    if [ "$got" -eq 17 ]; then ok "V5b: CYRIUS_MONOMORPH=$mm: a generic fn's Vec<T> / *Vec<T>, the accepted elements: exit 17"
    else bad "V5b: CYRIUS_MONOMORPH=$mm: exit $got, want 17"; fi
done
printf 'trait Show { fn show(self): i64; }\nfn f(v: Vec<dyn Show>): i64 { return 0; }\nsyscall(60, 0);\n' > "$T/v5c.cyr"
refused1 v5c "dyn Show cannot be a type argument" "V5c: \`Vec<dyn Show>\`: the dyn refusal alone (no Vec message)"
printf 'struct Vec { a; b; }\nstruct W<T> { a: T; }\nfn f(): i64 { var v: Vec; v.a = 3; var p: *Vec = &v; return v.a + sizeof(Vec); }\nsyscall(60, f());\n' > "$T/v5d.cyr"
exits v5d 19 "V5d: a program's own \`struct Vec\` is that struct (3 + 16)"
printf 'fn f(): i64 {\n    var v: Vec<nosuch> = 0;\n    return 3;\n}\nsyscall(60, f());\n' > "$T/v6.cyr"
rc=0; CYRIUS_MONOMORPH=0 "$CC" < "$T/v6.cyr" > "$T/v6.bin" 2> "$T/v6.err" || rc=$?
n=$(grep -c '^error' "$T/v6.err")
if [ "$rc" -ne 0 ] && [ "$n" -eq 1 ] && grep -qF "unknown type 'nosuch' as the Vec element of 'v'" "$T/v6.err"; then ok "V6: CYRIUS_MONOMORPH=0 refuses an unknown element too, once"
else bad "V6: CYRIUS_MONOMORPH=0: rc $rc, $n error(s)"; fi
# V7: the forks. The aarch64 and cx compilers are built from this tree by $CC; PE is $CC's own target.
if [ -f "$VR" ]; then
    for d in $(drivers sample=yes); do
        fk=${d#main_}
        if drv_cc "$d" "$T"; then
            ln -s "$T/$d" "$T/cc_$fk"
            rc=0; ( cd "$ROOT" && "$T/cc_$fk" < "$VR" > "$T/v7_$fk.bin" 2> "$T/v7_$fk.err" ) || rc=$?
            repro4 "v7_$fk" "V7 $fk: the filed repro through the $fk compiler"
        else bad "V7 $fk: NOT RUN — $DRV_WHY"; fi
    done
    rc=0; ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$VR" > "$T/v7_pe.bin" 2> "$T/v7_pe.err" ) || rc=$?
    repro4 v7_pe "V7 PE: the filed repro, CYRIUS_TARGET_WIN=1"
fi

# ── VP (6.7.14): every other `Vec<..>` position reads its T, and a Vec element's own `<..>` is read ─────────────
# (the user's D4 (a) and D5 (a), 2026-10-16; issues/archived/2026-10-14-vec-type-argument-unread-outside-annotations.md)
cat > "$T/vp0.cyr" <<'VEOF'
include "lib/vec.cyr"
struct Box<T> { v: T; }
struct H { items: Vec<Vec<nosuch1>>; more: Vec<Box<(i64, i64)>>; }
trait Sh { fn a(self, v: Vec<nosuch2>): i64; }
fn mv(): (Vec<nosuch3>, i64) { return (0, 1); }
fn idv<T>(x: T): T { return x; }
fn main(): i64 {
    var b: Box<Vec<nosuch4>>;
    var w: Vec<Box<nosuch5>> = 0;
    var a, c = mv();
    return idv<Vec<1 + 2>>(c) + 2;
}
syscall(60, main());
VEOF
UTA="as a type argument (a type argument is a struct, i8/i16/i32/i64, f32/f64, or a type parameter in scope)"
repro7() {   # <name> <what>: the filed repro's seven positions, once each, at their places, and nothing else
    n=$(grep -c '^error' "$T/$1.err")
    k=0
    for l in "3:27: unknown type 'nosuch1' as the Vec element of 'items'" "3:52: a tuple type cannot be a type argument" \
        "4:30: unknown type 'nosuch2' as the Vec element of 'v'" "5:15: unknown type 'nosuch3' as a Vec element" \
        "8:20: unknown type 'nosuch4' as a Vec element" "9:20: unknown type 'nosuch5' $UTA" \
        "11:20: expected a Vec element type, got number 1"; do
        if grep -qF "error:<source>:$l" "$T/$1.err"; then k=$((k + 1)); fi
    done
    if [ "$rc" -ne 0 ] && [ "$n" -eq 7 ] && [ "$k" -eq 7 ]; then ok "$2: the seven positions refused, once each"
    else bad "$2: rc $rc, $n error lines, $k of 7 at their places: $(grep '^error' "$T/$1.err" | head -7 | tr '\n' '|')"; fi
}
build vp0; repro7 vp0 "VP0: the filed repro verbatim (it compiled and exited 3)"
# D4: the five positions, an unknown name (V2's message) and `1 + 2` (V3's) at each
VPH='include "lib/vec.cyr"\nstruct Box<T> { v: T; n; }\nfn idv<T>(x: T): T { return x; }\n'
vpos fnest items "a field's nested \`Vec<Vec<..>>\`" "${VPH}"'struct H { items: Vec<Vec<%s>>; k; }\nfn f(): i64 { var h: H; h.k = 3; return h.k; }\nsyscall(60, f());\n'
vpos unest items "a union field's nested \`Vec<Vec<..>>\`" "${VPH}"'union U { items: Vec<Vec<%s>>; k; }\nsyscall(60, sizeof(U));\n'
vpos trp v "a trait member's parameter" "${VPH}"'trait Sh { fn a(self, v: Vec<%s>): i64; }\nsyscall(60, 3);\n'
vpos mret - "a multi-value return element" "${VPH}"'fn mv(): (Vec<%s>, i64) { return (0, 1); }\nfn f(): i64 { var a, c = mv(); return c; }\nsyscall(60, f());\n'
vpos targ - "a generic struct's type argument \`Box<Vec<..>>\`" "${VPH}"'fn f(): i64 { var b: Box<Vec<%s>>; b.n = 3; return b.n; }\nsyscall(60, f());\n'
vpos call - "an explicit call's type argument \`idv<Vec<..>>(c)\`" "${VPH}"'fn f(): i64 { var c = 1; return idv<Vec<%s>>(c) + 2; }\nsyscall(60, f());\n'
vpos tsz - "\`sizeof(Box<Vec<..>>)\`" "${VPH}"'fn f(): i64 { return sizeof(Box<Vec<%s>>); }\nsyscall(60, f());\n'
vpos tgen - "a generic fn's \`Box<Vec<..>>\` local, at i64, a struct and i64 again (once)" "${VPH}"'struct Pt { x; y; }\nfn g<T>(x: T): i64 { var b: Box<Vec<%s>>; return 1; }\nfn f(): i64 { var p: Pt; return g(1) + g(p) + g(2); }\nsyscall(60, f());\n'
# D5: a generic element's own list, read as that struct's annotation reads it (the type-argument messages)
vel() {   # <id> <what> <source, %s the argument>
    printf "$3" "nosuch" > "$T/vq2_$1.cyr"
    printf "$3" "1 + 2" > "$T/vq3_$1.cyr"
    printf "$3" "(i64, i64)" > "$T/vq4_$1.cyr"
    refused1 "vq2_$1" "unknown type 'nosuch' $UTA" "VQ2 $1: $2, an unknown name"
    refused1 "vq3_$1" "a type argument is a type name, got number 1" "VQ3 $1: $2, \`1 + 2\`"
    refused1 "vq4_$1" "a tuple type cannot be a type argument" "VQ4 $1: $2, a tuple"
}
vel loc "a local's \`Vec<Box<..>>\`" "${VPH}"'fn f(): i64 { var w: Vec<Box<%s>> = 0; return 3; }\nsyscall(60, f());\n'
vel fld "a field's \`Vec<Box<..>>\`" "${VPH}"'struct H { more: Vec<Box<%s>>; k; }\nfn f(): i64 { var h: H; h.k = 3; return h.k; }\nsyscall(60, f());\n'
vel par "a parameter's \`Vec<Box<..>>\`" "${VPH}"'fn g(v: Vec<Box<%s>>): i64 { return 1; }\nsyscall(60, g(0));\n'
vel nest "\`Vec<Vec<Box<..>>>\`" "${VPH}"'fn f(): i64 { var w: Vec<Vec<Box<%s>>> = 0; return 3; }\nsyscall(60, f());\n'
vel deep "a field's \`Vec<Box<Box<..>>>\`" "${VPH}"'struct H { more: Vec<Box<Box<%s>>>; k; }\nsyscall(60, sizeof(H));\n'
vel gen "a generic fn's \`Vec<Box<..>>\` local, three instances (once)" "${VPH}"'struct Pt { x; y; }\nfn g<T>(x: T): i64 { var w: Vec<Box<%s>> = 0; return 1; }\nfn f(): i64 { var p: Pt; return g(1) + g(p) + g(2); }\nsyscall(60, f());\n'
printf "${VPH}"'struct Two<A, B> { a: A; b: B; }\nstruct H { m: Vec<Two<i32, Box<nosuch>>>; }\nsyscall(60, sizeof(H));\n' > "$T/vq5.cyr"
refused1 vq5 "unknown type 'nosuch' $UTA" "VQ5: a field's \`Vec<Two<i32, Box<nosuch>>>\` (a nested list's second argument)"
# Kept: every accepted spelling compiles, and a field's Vec<Box<..>> element mints nothing mid-definition (H's layout)
cat > "$T/vpk.cyr" <<'VEOF'
include "lib/vec.cyr"
struct Pt { x; y; }
struct Box<T> { v: T; n; }
struct Two<A, B> { a: A; b: B; }
struct H { a; c: Vec<Box<Pt>>; e: Vec<Vec<Box<i32>>>; m: Vec<Two<Pt, Box<i16>>>; d; }
struct W<T> { v: Vec<Box<T>>; k: T; }
trait Sh { fn a(self, v: Vec<Box<i64>>, u: Vec<Vec<i64>>): i64; }
fn idv<T>(x: T): T { return x; }
fn gv<T>(v: Vec<Box<T>>, x: T): i64 { var w: Vec<Box<T>> = v; return x; }
fn mv(): (Box<Box<i32>>, i64, Vec<Box<i64>>) { return (0, 1, 2); }
fn main(): i64 {
    var h: H;
    h.a = 1; h.d = 40;
    var b: Box<Vec<i64>>;
    b.n = 2;
    var w: W<Pt>;
    w.k.y = 7;
    var x, y, z = mv();
    return h.a + h.d + sizeof(H) + b.n + idv<Vec<i64>>(3) + idv<Vec<Box<Pt>>>(4) + gv<i32>(0, 5) + w.k.y + y + z + sizeof(Box<Vec<Pt>>) + sizeof(W<Pt>);
}
syscall(60, main());
VEOF
exits vpk 145 "VPK: kept — Vec<Box<i64>> / Vec<Vec<Box<..>>> / Vec<Two<..>> fields (H 40 B, d at its offset), Box<Vec<i64>>, idv<Vec<..>>(x), a generic's Vec<Box<T>>, a trait's Vec<Box<i64>>, (Box<Box<i32>>, i64, Vec<Box<i64>>)"
# VP7: the forks — the filed repro through the aarch64 and cx compilers built from this tree, and the PE target
for fk in aarch64 cx; do
    if [ -s "$T/cc_$fk" ]; then
        rc=0; ( cd "$ROOT" && "$T/cc_$fk" < "$T/vp0.cyr" > "$T/vp7_$fk.bin" 2> "$T/vp7_$fk.err" ) || rc=$?
        repro7 "vp7_$fk" "VP7 $fk: the filed repro through the $fk compiler"
    else bad "VP7 $fk: NOT RUN — no $fk compiler (V7 builds it)"; fi
done
rc=0; ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$T/vp0.cyr" > "$T/vp7_pe.bin" 2> "$T/vp7_pe.err" ) || rc=$?
repro7 vp7_pe "VP7 PE: the filed repro, CYRIUS_TARGET_WIN=1"

# UL (6.7.16, f16 FF6; met with issues/archived/2026-10-19-struct-and-union-fields-need-no-separator.md): an UNKNOWN field type
# written with a type-argument list (`a: Zt<i64>`) is its one "unknown type" error — the list is stepped with it. It
# was left for the field loop: "expected identifier, got '<'" at the same column, and that latch swallowed the next
# field's own error (UL1's `b: Zq<..>`). The struct and union arms share `_add_named_field`. Exact lines on the x86_64,
# PE and Mach-O compilers and the aarch64 / cx compilers built from this tree (V7's).
# MUTATION (2026-10-21, f16 FF6, a scratch copy, its 2-stage cycc, this gate run from it): `_add_named_field` without
# its SKIP_GENERICS -> RED UL on every leg (four "expected identifier, got '<'", `Zq` lost).
printf 'struct Box<T> { v: T; }\nstruct P { a: Zt<i64>; b: Zq<Box<i64>>; }\nunion U { a: Zt<i64>; }\nstruct R { a: Zt<i64> }\nstruct Q { a: Zt<i64> b; }\nfn h(): i64 { return zz; }\nsyscall(60, h());\n' > "$T/ul.cyr"
UF="for struct field 'a'"
printf '%s\n' "error:<source>:2:15: unknown type 'Zt' $UF" "error:<source>:2:27: unknown type 'Zq' for struct field 'b'" \
    "error:<source>:3:14: unknown type 'Zt' $UF" "error:<source>:4:15: unknown type 'Zt' $UF" \
    "error:<source>:5:15: unknown type 'Zt' $UF" "error:<source>:5:23: expected ';' between struct fields" \
    "error:<source>:6:22: undefined variable 'zz' (missing include or enum?)" > "$T/ul.want"
for leg in x86 pe macho aarch64 cx; do
    rc=0
    case "$leg" in
        x86)   ( cd "$ROOT" && "$CC" < "$T/ul.cyr" > "$T/ul_$leg.bin" 2> "$T/ul_$leg.err" ) || rc=$? ;;
        pe)    ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$T/ul.cyr" > "$T/ul_$leg.bin" 2> "$T/ul_$leg.err" ) || rc=$? ;;
        macho) ( cd "$ROOT" && CYRIUS_MACHO=1 "$CC" < "$T/ul.cyr" > "$T/ul_$leg.bin" 2> "$T/ul_$leg.err" ) || rc=$? ;;
        *)     if [ ! -s "$T/cc_$leg" ]; then bad "UL $leg: NOT RUN — no $leg compiler (V7 builds it)"; continue; fi
               ( cd "$ROOT" && "$T/cc_$leg" < "$T/ul.cyr" > "$T/ul_$leg.bin" 2> "$T/ul_$leg.err" ) || rc=$? ;;
    esac
    grep -E '^(error|warning)' "$T/ul_$leg.err" > "$T/ul_$leg.got" || true
    if [ "$rc" -eq 0 ]; then bad "UL $leg: BUILT (rc 0)"
    elif ! cmp -s "$T/ul_$leg.got" "$T/ul.want"; then bad "UL $leg: got $(tr '\n' '|' < "$T/ul_$leg.got")"
    else ok "UL $leg: an unknown field type's <..> is stepped with its one error, the next field's own kept"; fi
done

# UC (6.7.16, f16 FF6; met with issues/archived/2026-10-19-struct-and-union-fields-need-no-separator.md): a field type's refusal
# is reported AT the type's name — "unknown type 'Zt' for struct field 'a'", a union's, "makes a struct contain itself"
# (plain and generic), a `Vec<Zt>` element, "is declared after its use" (a bare `Vec`, a struct), "vector type ...
# cannot be a struct field type". The caret stood one token past the name (`a: Zt;` at the `;`, `Vec<Zt>` at the `>`,
# `a: Zt }` at the `}`), while `a: *Zt` and every other position point at it (`_fty_at`). Exact lines, five legs.
# MUTATION (2026-10-21, f16 FF6, the scratch-copy procedure above): `_fty_at` answering the cursor -> RED UC on every
# leg (each line one token right) and UL with it.
printf 'struct A1 { a: Zt; }\nunion A2 { a: Zt; }\nstruct A3 { a: A3; }\nstruct A4<T> { w: A4<T>; }\nstruct A5 { v: Vec<Zt>; }\nstruct A6 { v: Vec; }\nstruct A7 { a: A8; }\nstruct A8 { b; }\nstruct A9 { a: f64v4; }\nstruct B1 { a: Zt }\nstruct Vec { a; }\nfn h(): i64 { return zz; }\nsyscall(60, h());\n' > "$T/uc.cyr"
printf '%s\n' "error:<source>:1:16: unknown type 'Zt' $UF" "error:<source>:2:15: unknown type 'Zt' $UF" \
    "error:<source>:3:16: field 'a' makes a struct contain itself: 'A3'" \
    "error:<source>:4:19: field 'w' makes a struct contain itself: 'A4'" \
    "error:<source>:5:20: unknown type 'Zt' for struct field 'v'" \
    "error:<source>:6:16: struct field type 'Vec' is declared after its use; declare it before 'A6'" \
    "error:<source>:7:16: struct field type 'A8' is declared after its use; declare it before 'A7'" \
    "error:<source>:9:16: vector type 'f64v4' cannot be a struct field type; field 'a'" \
    "error:<source>:10:16: unknown type 'Zt' $UF" \
    "error:<source>:12:22: undefined variable 'zz' (missing include or enum?)" > "$T/uc.want"
for leg in x86 pe macho aarch64 cx; do
    rc=0
    case "$leg" in
        x86)   ( cd "$ROOT" && "$CC" < "$T/uc.cyr" > "$T/uc_$leg.bin" 2> "$T/uc_$leg.err" ) || rc=$? ;;
        pe)    ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "$T/uc.cyr" > "$T/uc_$leg.bin" 2> "$T/uc_$leg.err" ) || rc=$? ;;
        macho) ( cd "$ROOT" && CYRIUS_MACHO=1 "$CC" < "$T/uc.cyr" > "$T/uc_$leg.bin" 2> "$T/uc_$leg.err" ) || rc=$? ;;
        *)     if [ ! -s "$T/cc_$leg" ]; then bad "UC $leg: NOT RUN — no $leg compiler (V7 builds it)"; continue; fi
               ( cd "$ROOT" && "$T/cc_$leg" < "$T/uc.cyr" > "$T/uc_$leg.bin" 2> "$T/uc_$leg.err" ) || rc=$? ;;
    esac
    grep -E '^(error|warning)' "$T/uc_$leg.err" > "$T/uc_$leg.got" || true
    if [ "$rc" -eq 0 ]; then bad "UC $leg: BUILT (rc 0)"
    elif ! cmp -s "$T/uc_$leg.got" "$T/uc.want"; then bad "UC $leg: got $(tr '\n' '|' < "$T/uc_$leg.got")"
    else ok "UC $leg: every field-type refusal is reported at the type's name"; fi
done

if [ "$fails" -ne 0 ]; then echo "FAIL: struct_field_type_unknown_refused — $fails axis(es) red"; exit 1; fi
echo "PASS: struct_field_type_unknown_refused — an unknown field type is refused by name (A-B, D-G), a field type declared below its use says 'declare it before' (C), every accepted spelling builds at its documented width (H), Str needs its include (I), a struct containing itself is refused (J), a different struct type into a struct field is refused (K), a \`Vec<T>\` annotation reads its T as the field form does (V), in every other position too, and a Vec element's own \`<..>\` is read (VP / VQ, 6.7.14), an unknown field type's list stepped with it (UL), each refusal at the type's name (UC)"
