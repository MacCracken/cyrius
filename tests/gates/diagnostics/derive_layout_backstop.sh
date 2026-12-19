#!/bin/sh
# derive_layout_backstop.sh — 6.6.7 bite 5: a `#derive` whose field table disagrees with the
# parser's struct layout FAILS THE BUILD instead of generating code against the wrong offsets.
#
# ⛔ WHY. `#derive` computes field offsets itself, from its own read of the body, and the parser
# computes the struct's real layout; every accessor and codec trusts the derive's numbers. For
# years they disagreed SILENTLY on ordinary shapes (a comment in the body, `x : i8`), and the
# accessors stored past the struct. The body walk is fixed (PP_DERIVE_FIELDS); this backstop is
# what makes any REMAINING disagreement loud. The one known remaining case is a field typed with
# a struct that is not itself `#derive`d: the derive cannot see its size and uses 8, the parser
# uses the real size, and `Outer_y` read the wrong word with rc 0 (measured: 55 where 77 was
# stored, sizeof 24 against the derive's 16).
#
# ⚠ WHERE THE CHECK LIVES IS PART OF THE CONTRACT. It is an `#assert sizeof(<Name>) == <size>`
# inside the FIRST generated fn body, never after the struct: a top-level `#assert` is a
# statement, and the first top-level statement ends the declaration phase, so every struct or
# enum declared after a derived struct would be rejected (`unexpected struct`). Axis D pins that.
#
#   A  nested non-derived 16-byte struct under accessors  -> refused, message names the cause,
#      and the error points at the derived struct's line
#   B  the same under Serialize                           -> refused by the backstop FIRST
#   C  control: the nested struct IS derived               -> builds, accessor reads offset 16
#   D  a struct AND an enum declared after a derived struct -> build and run (placement)
#   E  a body the parser rejects                           -> the parser's located error, and
#      NO backstop message stacked on top of it (the walk stopped, so it is not armed)
#   E2 (6.7.23) the same for what HOLDS the refused type: a derived struct with a field of it says nothing of its own
#      layout behind the parser's error (it did: the refused type has no size to hold one against)
#   J  (6.7.23) an `enum E: union` with a payload of a plain struct: the derive cannot see its size, so the payload is refused
#      by name, also beside a larger one, where the two sizes agree; with the struct derived the enum builds at its real size
#   K  (6.7.23) a field the parser refuses and the walk reads on: one error for the struct, for each that holds it, an `E: union`
#      too, under every derive; a program's own `#assert` of its size says nothing either, and one of another type still does
#   F  a derived struct NAME declared twice with a different LAYOUT -> refused, by the
#      redefinition's own message naming the struct (6.6.11; it was exempt, and built rc 0 with
#      the second definition's accessors running against the first's layout). Four shapes: a
#      different size (two rows), the SAME size with the fields swapped, the same names and
#      offsets with a narrower last field, and the same names and size with a field moved
#   G  controls: the same name declared twice IDENTICALLY (agnosys + sigil vendored side by side
#      in nine repos), or with the same field names at the same offsets and other field TYPES
#      (garjan + prani's DcBlocker: f64 then i64) -> build and run
#   H  (6.7.21's a29) a struct field typed with a `#derive`d enum builds at any number of variants: the
#      derive sizes it as the 8-byte value the parser lays out (PP_DERIVE_FSZ; it used the enum's member
#      table, 8 bytes a variant, so at TWO variants the backstop refused the struct, naming a struct).
#      h1 two variants under Serialize: builds with no diagnostic, sizeof 16, written by name, both
#      decoders read it by name; h2 one variant: the same, and no `undefined function 'E_from_json'`
#      warning (the pairs form called one no derive writes); h3 two variants under accessors: `S_n`
#      reads offset 8; h4 a derived enum in a program WITHOUT lib/result.cyr builds as through 6.7.20 (the
#      warnings `undefined function 'Ok'` / `'Err'` of the unreachable `E_from_json_str`, no error) and
#      writes by name; h5 the same program shape with one- and two-variant enum fields and a `Vec<E>` whose
#      struct's scanner `S_from_json_str` is reachable: builds (no reachable undefined fn) and decodes each
#      by name — the field reader the enum's derive writes (`_E_from_json_val`) compares the names itself
#      and never reaches `E_from_json_str`'s Result (through 6.7.20 a program decoding a one-variant field
#      so built and left it 0). CYCC= the tree before (93b330527) -> RED 4 (h1, h3 and h5 refused by the
#      backstop, h2 for its reachable undefined `E_from_json`); the reader calling `E_from_json_str` (a29's
#      first cut, f4f8f4562) -> h5 RED alone (refused: reachable undefined `Ok` / `Err`).
#   I  (6.7.21's a33) a `#derive` sees the types `#derive`d in the files included above it, as if both sat in one
#      file; (6.7.21's a41) and an enum derived BELOW it — later in its file, or in a file read later — by name, as
#      one derived above it. i1 the issue's nested shape: the entry's struct over a struct derived in an included file
#      builds (6.7.20: refused by this backstop, naming a struct that IS derived) and decodes; i2 an enum derived in a
#      file included AFTER the struct, i3 the same one include deeper (the entry includes a file that includes the
#      struct's file, then derives the enum), and their one-file control: each builds with no warning, written and
#      decoded by name by both decoders (through a33 the forward reference: written `null`, `warning: undefined
#      function 'F_from_json'`, the reachable `T_from_json` refused; at 879b652d3, a29 before a33, i3's deeper struct
#      was derived last and decoded it; 6.7.20 refused i3 at the layout backstop); i4 a nested STRUCT derived after the
#      struct: the parser's refusal at the struct's line, as in one file (unchanged by a41); i5 the lines of a derive
#      that waited for the include walk: an error inside its body, one after it, and the backstop at a K&R struct's
#      `}` line, each where it is written; i6 the include-nesting cap counts include walks, not the walk that expands
#      the derives (a41): a 16-deep include chain whose deepest file holds a `#derive` builds and runs its accessors,
#      as through 6.7.20, and a 17-deep one is refused by name (`preprocessor include nesting exceeded 16 levels`);
#      i7 a plain derive the derive refuses (`Vec<Str>`) is refused in the expansion walk: after a stray `#else` below
#      it (both reported, the `#else` first), and not at all past an `include` that cannot be opened (6.7.20 refused
#      the derive first, alone).
#      CYCC= the tree before a41 (e4f995f0e) -> RED 4 (the control, i2, i3 refused; i7); no enum name recorded early
#      (the `_pp_dfwd_add` call dropped from pass.cyr's `_pp_derive_line`) -> RED 3 (the control, i2, i3); the entry's
#      derives expanded where PP_PASS meets them (`_pp_dcarry = 0;` at PP_PASS's start) -> RED 4 (i1, the control, i2,
#      i7); the derives expanded one walk early, in the walk after PP_PASS whatever it read (PP_IFDEF_PASS's `dexp` set
#      on `_pp_dheld` alone) -> i2 RED; the cap counting the expansion walk as an include level (PP_IFDEF_PASS's
#      `if (iter >= 16) {`, the `+ dexp` dropped) -> i6 RED (the 16-deep chain refused).
#
# Mutations: remove the backstop (6.6.7 bite 5's own V2) -> A and B build rc 0, RED. Emit it at
# top level after the struct -> C and D RED (`unexpected struct`). Arm it after a stopped walk
# -> E RED. Skip it for a redefined name (6.6.7-6.6.10) -> F RED. Compare the size only (the
# first 6.6.11 cut) -> the swapped-fields F row RED. Drop the size / name / offset comparison
# -> the narrower-last-field / swapped / moved F row RED. Refuse any second definition -> G RED.
# mutant: refused_has_size src/frontend/parse/types/slice_type.cyr _tn_sizeof "if (_sd_refused(_tn_val(c)) == 1) {" => "if (_sd_refused(_tn_val(c)) == 2) {" -> "K:"
# mutant: holder_has_size src/frontend/parse/types/struct_def.cyr _sd_end "elif (_sd_holds(S, sid - 1) == 1) {" => "elif (_sd_holds(S, sid - 1) == 2) {" -> "K:"
# mutant: early_refusal src/frontend/parse/types/struct_def.cyr _sd_end "if (_ann_said(S, b0, GTI(S)) == 1) {" => "if (_ann_said(S, b0, GTI(S)) == 2) {" -> "K:"
# mutant: enum_has_size src/frontend/parse/types/enum_union.cyr _eu_end "if (_sd_refused(_eu_usi + 1) == 1) {" => "if (_sd_refused(_eu_usi + 1) == 2) {" -> "K:"
# mutant: every_assert_dropped src/frontend/parse/types/slice_type.cyr _tn_sizeof "if (_sd_refused(_tn_val(c)) == 1) {" => "if (_sd_ref != 0) {" -> "K2"
# mutant: enum_disarms src/frontend/lex/pp/derive.cyr PP_DFSZ "if (load64(_pp_derive_isen + (r - 1) * 8) != 1) {" => "if (r > 0) {" -> "K3"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: derive_layout_backstop: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: derive_layout_backstop: mktemp -d failed"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT"
fails=0
ok()  { echo "  ok   $1"; }
bad() { echo "  FAIL $1"; fails=$((fails + 1)); }
MSG='field offsets disagree with the struct layout'
HDR='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/result.cyr"
include "lib/io.cyr"
include "lib/bayan.cyr"'
build() {   # <name> -> rc in $rc, stderr in $T/<name>.err
    rc=0
    "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$?
}

# --- A: accessors, nested non-derived struct ---
printf '%s\nstruct Inner { a; b; }\n#derive(accessors)\nstruct Outer {\n    x: Inner;\n    y;\n}\nfn main() { return 0; }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/a.cyr"
build a
want_line=$(grep -n '^}' "$T/a.cyr" | head -1 | cut -d: -f1)
if [ "$rc" -eq 0 ]; then bad "A: nested non-derived struct under accessors BUILT (rc 0) — the layout disagreement is silent"
elif ! grep -q "$MSG" "$T/a.err"; then bad "A: refused, but not by the backstop: $(grep -v '^ ' "$T/a.err" | head -1)"
elif ! grep -q "^error:<source>:$want_line:" "$T/a.err"; then bad "A: backstop fired but not at the struct's line $want_line: $(grep -v '^ ' "$T/a.err" | head -1)"
else ok "A: accessors over a non-derived nested struct are refused at line $want_line"; fi

# --- B: Serialize, same shape ---
printf '%s\nstruct Inner { a; b; }\n#derive(Serialize)\nstruct Outer { x: Inner; y; }\nfn main() { return 0; }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/b.cyr"
build b
first=$(grep -E '^(error|warning)' "$T/b.err" | grep -v 'unreachable' | head -1)
if [ "$rc" -eq 0 ]; then bad "B: nested non-derived struct under Serialize BUILT (rc 0)"
elif ! printf '%s' "$first" | grep -q "$MSG"; then bad "B: the first diagnostic is not the backstop: $first"
else ok "B: Serialize over a non-derived nested struct is refused by the backstop first"; fi

# --- C: control — the nested struct is derived, so the sizes agree ---
printf '%s\n#derive(accessors)\nstruct Inner { a; b; }\n#derive(accessors)\nstruct Outer { x: Inner; y; }\nfn main() { var o = alloc(sizeof(Outer)); store64(o + 16, 77); store64(o + 8, 55); return Outer_y(o); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/c.cyr"
build c
if [ "$rc" -ne 0 ]; then bad "C: a derived nested struct was refused — the backstop fires on agreement: $(grep -v '^ ' "$T/c.err" | head -1)"
else
    chmod +x "$T/c.bin"; crc=0; "$T/c.bin" || crc=$?
    if [ "$crc" -eq 77 ]; then ok "C: derived nested struct builds; Outer_y reads offset 16 (77)"
    else bad "C: Outer_y returned $crc, want 77"; fi
fi

# --- D: declarations after a derived struct still parse (the check is not top-level) ---
printf '%s\n#derive(accessors)\nstruct P { a: i8; b: i64; }\nstruct Q { c; d; }\nenum E { E_A = 3; E_B = 4; }\n#derive(Serialize)\nstruct R { e: i32; }\nfn main() { var p = alloc(sizeof(P)); P_set_b(p, 30); return P_b(p) + sizeof(Q) + E_B + sizeof(R); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/d.cyr"
build d
if [ "$rc" -ne 0 ]; then bad "D: a struct/enum after a derived struct was rejected — the check ended the declaration phase: $(grep -v '^ ' "$T/d.err" | head -1)"
else
    chmod +x "$T/d.bin"; drc=0; "$T/d.bin" || drc=$?
    if [ "$drc" -eq 54 ]; then ok "D: struct + enum + derive after a derived struct build and run (54)"
    else bad "D: ran with $drc, want 54 (30 + 16 + 4 + 4)"; fi
fi

# --- E: a malformed body is the parser's error, alone ---
printf '#derive(accessors)\nstruct P { a = 3; b; }\nvar r = 0;\n' > "$T/e.cyr"
build e
if [ "$rc" -eq 0 ]; then bad "E: a malformed body built (rc 0)"
elif ! grep -q '^error:<source>:2:' "$T/e.err"; then bad "E: the parser's located error is missing: $(grep -v '^ ' "$T/e.err" | head -1)"
elif grep -q "$MSG" "$T/e.err"; then bad "E: the backstop fired on top of the parse error — it must not be armed after a stopped walk"
else ok "E: a malformed body reports the parser's error at line 2, and only that"; fi

# --- E2: ... and so is its holder ---
printf '%s\n#derive(Serialize)\nstruct Q { a; b = 4; c; }\n#derive(Serialize)\nstruct T { k; p: Q; v: Vec<Q>; }\nfn f(): i64 { var sb = str_builder_new(); T_to_json(0, sb); return 0; }\nvar r = f();\n' "$HDR" > "$T/e2.cyr"
build e2
if [ "$rc" -eq 0 ]; then bad "E2: a malformed body built (rc 0)"
elif [ "$(grep -cE '^(error|warning)' "$T/e2.err")" -ne 1 ]; then bad "E2: the holder of a refused type has an error of its own: $(grep -E '^(error|warning)' "$T/e2.err" | tail -1)"
else ok "E2: a struct that holds a type the parser refuses says nothing more"; fi

# --- K: a field the parser refuses where the walk goes on (6.7.23) ---
TR='trait Tr { fn m(self): i64; }'
while IFS='|' read -r kb kerr; do
    for kd in accessors Serialize Debug; do
        printf '%s\n%s\n#derive(%s)\nstruct Q { %s }\n#derive(%s)\nstruct T { k; p: Q; m; }\n#derive(%s)\nstruct U { t: T; n; }\nvar r = 0;\n' "$HDR" "$TR" $kd "$kb" $kd $kd > "$T/k.cyr"
        build k
        if [ "$rc" -ne 0 ] && [ "$(grep -cE '^(error|warning)' "$T/k.err")" -eq 1 ] && grep -q "$kerr" "$T/k.err"; then ok "K: { $kb } under $kd, held by two"
        else bad "K: { $kb } under $kd, held by two: rc $rc, $(grep -E '^(error|warning)' "$T/k.err" | cut -c1-110 | paste -sd'|' -)"; fi
    done
done <<'EOK'
a: i64, b;|:12:18: expected identifier, got ','
a; f: *dyn Tr; z;|:12:19: a pointer to dyn Tr is refused
a; f: *const i64; z;|:12:19: expected identifier, got reserved keyword 'const'
a; f: *if; z;|:12:19: expected identifier, got reserved keyword 'if'
EOK
for kt in 'Vec<i64>[2]' 'Vec<Vec<i64>>[2]'; do
    printf '%s\n#derive(Debug)\nstruct Q { a; q: %s; z; }\n#derive(Debug)\nstruct T { k; p: Q; m; }\nvar r = 0;\n' "$HDR" "$kt" > "$T/k.cyr"
    build k
    if [ "$rc" -ne 0 ] && [ "$(grep -cE '^(error|warning)' "$T/k.err")" -eq 1 ] && grep -q ":11:18: array field 'q' takes an integer" "$T/k.err"; then ok "K: { q: $kt; } under Debug, held"
    else bad "K: { q: $kt; } under Debug, held: rc $rc, $(grep -E '^(error|warning)' "$T/k.err" | cut -c1-110 | paste -sd'|' -)"; fi
done
printf '%s\n#derive(Serialize)\nstruct Q { a: i64, b; }\n#derive(Serialize)\nenum E: union { W(); V(Q); }\n#derive(Serialize)\nstruct H { e: E; v: Q[2]; k; }\nvar r = 0;\n' "$HDR" > "$T/k.cyr"
build k
if [ "$rc" -ne 0 ] && [ "$(grep -cE '^(error|warning)' "$T/k.err")" -eq 1 ]; then ok "K: a payload and an array of a refused struct, held"
else bad "K: a payload and an array of a refused struct, held: rc $rc, $(grep -E '^(error|warning)' "$T/k.err" | cut -c1-110 | paste -sd'|' -)"; fi
printf 'struct Q { a: i64, b; }\n#assert sizeof(Q) == 16, "of Q"\n#assert sizeof(i64) == 4, "of another"\nstruct P { a; }\n#assert sizeof(P) == 4, "of P"\nvar r = 0;\n' > "$T/k.cyr"
build k
kw=$(grep -E '^(error|warning)' "$T/k.err" | paste -sd'|' -)
if [ "$kw" = "error:<source>:1:18: expected identifier, got ','|error:<source>:3:27: #assert failed: of another|error:<source>:5:25: #assert failed: of P" ]; then
    ok "K2: a program's own #assert: none of the refused struct's size, the others said"
else bad "K2: a program's own #assert: $kw"; fi
# a refused plain enum has its 8 bytes: the struct that holds it, and a plain struct, is still checked
printf '%s\nstruct Inner { a; b; }\n#derive(Serialize)\nenum C { A = ; B; }\n#derive(accessors)\nstruct T { c: C; i: Inner; z; }\nvar r = 0;\n' "$HDR" > "$T/k.cyr"
build k
if [ "$rc" -ne 0 ] && grep -q "^error:<source>:14:.*$MSG" "$T/k.err"; then ok "K3: a struct that holds a refused plain enum keeps its own check"
else bad "K3: a struct that holds a refused plain enum: rc $rc, $(grep -E '^(error|warning)' "$T/k.err" | cut -c1-110 | paste -sd'|' -)"; fi

# --- J: a payload of a struct the derive cannot see ---
for jv in "V(Inner);" "V(Inner); X(Big);"; do
    printf '%s\nstruct Inner { a; b; }\n#derive(Serialize)\nstruct Big { a; b; c; }\n#derive(Serialize)\nenum E: union { %s }\nvar r = 0;\n' "$HDR" "$jv" > "$T/j.cyr"
    build j
    if [ "$rc" -ne 0 ] && [ "$(grep -c '^error' "$T/j.err")" -eq 1 ] && grep -q "variant 'V' of E carries Inner, which has no JSON codec" "$T/j.err"; then
        ok "J: a payload of a plain struct is refused by name ({ $jv })"
    else bad "J: a payload of a plain struct ({ $jv }): rc $rc, $(grep -m1 '^error' "$T/j.err")"; fi
done
printf '%s\n#derive(Serialize)\nstruct Inner { a: i8; b: i32; }\n#derive(Serialize)\nenum E: union { V(Inner); X(i8); }\nfn f(): i64 { var sb = str_builder_new(); var e = X(3); E_to_json(&e, sb); return sizeof(E) + str_len(str_builder_build(sb)); }\nvar r = f(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/j2.cyr"
build j2
if [ "$rc" -ne 0 ]; then bad "J: a payload of a derived 5-byte struct was refused: $(grep -m1 '^error' "$T/j2.err")"
else
    chmod +x "$T/j2.bin"; jrc=0; "$T/j2.bin" || jrc=$?
    if [ "$jrc" -eq 20 ]; then ok "J: with the struct derived the enum builds at its real size, 13 bytes"
    else bad "J: ran with $jrc, want 20 (13 + the 7 bytes of {\"X\":3})"; fi
fi

# --- F: a REDEFINED derived struct name with a different layout is refused (6.6.11) ---
# The parser keeps the FIRST layout, so the second definition's accessors run against it:
# SP_set_backend (offset 8 in the 3-field SP) wrote over the first SP's `alive`, on a larger
# second definition past its sizeof, and with the fields swapped at the same size every setter
# wrote the other field (75 where 57 was meant). 6.6.7-6.6.10 exempted a redefined name for the
# older kavach (two `struct SpawnedProcess`); every consumer now vendors kavach 3.13.1 (one).
RMSG="is defined again with different field names, order or size"
frow() {   # <name> <struct> <what>
    build "$1"
    if [ "$rc" -eq 0 ]; then bad "F: $3 BUILT (rc 0)"
    elif ! grep -q "#derive: struct '$2' $RMSG" "$T/$1.err"; then
        bad "F: $3 refused, but not by the redefinition message naming '$2': $(grep '^error' "$T/$1.err" | head -1)"
    elif grep -q "$MSG" "$T/$1.err"; then bad "F: $3: the nested-struct hint was printed for a redefinition"
    else ok "F: $3 is refused, naming '$2'"; fi
}
printf '%s\n#derive(accessors)\nstruct SP { pid; alive; exit_code; cg; lp; }\n#derive(accessors)\nstruct SP { pid; backend; started_at; }\nfn main() { var s = alloc(24); SP_set_backend(s, 7); return SP_backend(s) + sizeof(SP); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/f.cyr"
frow f SP "a redefinition at a different size (40 B then 24 B)"
printf '%s\n#derive(accessors)\nstruct A { s; e; p; timestamp; h; ph; }\n#derive(accessors)\nstruct A { timestamp; op; c; i; u; r; rm; m; }\nfn main() { var a = alloc(64); A_set_m(a, 5); return A_m(a); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/f2.cyr"
frow f2 A "the premise-S d2 shape (48 B then 64 B)"
printf '%s\n#derive(accessors)\nstruct SW { x; y; }\n#derive(accessors)\nstruct SW { y; x; }\nfn main() { var a: SW; SW_set_x(&a, 5); SW_set_y(&a, 7); return a.x * 10 + a.y; }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/f3.cyr"
frow f3 SW "a same-size redefinition with the fields swapped"
printf '%s\n#derive(accessors)\nstruct NW { a; b; }\n#derive(accessors)\nstruct NW { a; b: i32; }\nfn main() { var n: NW; NW_set_b(&n, 3); return NW_b(&n); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/f4.cyr"
frow f4 NW "the same names and offsets with a narrower last field (16 B then 12 B)"
printf '%s\n#derive(accessors)\nstruct MV { a: i32; b; }\n#derive(accessors)\nstruct MV { a; b: i32; }\nfn main() { var m: MV; MV_set_b(&m, 3); return MV_b(&m); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/f5.cyr"
frow f5 MV "the same names and size with a field moved (b at 4, then at 8; 12 B both)"

# --- G: controls — the same field names at the same offsets still build ---
printf '%s\n#derive(accessors)\nstruct CE { host; pin; }\n#derive(accessors)\nstruct CE { host; pin; }\nfn main() { var c = alloc(16); CE_set_pin(c, 9); return CE_pin(c) + sizeof(CE); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/g1.cyr"
build g1
if [ "$rc" -ne 0 ]; then bad "G: an IDENTICAL redefinition (agnosys + sigil) no longer builds: $(grep '^error' "$T/g1.err" | head -1)"
else
    chmod +x "$T/g1.bin"; grc=0; "$T/g1.bin" || grc=$?
    if [ "$grc" -eq 25 ]; then ok "G: an identical redefinition builds and runs (25)"
    else bad "G: an identical redefinition ran with $grc, want 25"; fi
fi
printf '%s\n#derive(accessors)\nstruct DB { xp: f64; yp: f64; r: f64; }\n#derive(accessors)\nstruct DB { xp: i64; yp: i64; r: i64; }\nfn main() { var d = alloc(24); DB_set_r(d, 4); return DB_r(d) + sizeof(DB); }\nvar r = main(); syscall(SYS_EXIT, r);\n' "$HDR" > "$T/g2.cyr"
build g2
if [ "$rc" -ne 0 ]; then bad "G: a same-layout redefinition with other field types (garjan + prani) no longer builds: $(grep '^error' "$T/g2.err" | head -1)"
else
    chmod +x "$T/g2.bin"; grc=0; "$T/g2.bin" || grc=$?
    if [ "$grc" -eq 28 ]; then ok "G: a same-layout redefinition with other field types builds and runs (28)"
    else bad "G: a same-layout redefinition with other field types ran with $grc, want 28"; fi
fi

# --- H: a field typed with a derived enum builds at any number of variants and decodes by name (6.7.21's a29) ---
# hrow <name> <what>: built with no error and no undefined-function warning, and run: exit 42.
hrow() {
    build "$1"
    if [ "$rc" -ne 0 ] || grep -q '^error' "$T/$1.err"; then bad "H: $2 was refused: $(grep -m1 '^error' "$T/$1.err")"
    elif grep -q 'undefined function' "$T/$1.err"; then bad "H: $2: $(grep -m1 'undefined function' "$T/$1.err")"
    else
        chmod +x "$T/$1.bin"; hrc=0; "$T/$1.bin" || hrc=$?
        if [ "$hrc" -eq 42 ]; then ok "H: $2"
        else bad "H: $2 ran with $hrc, want 42"; fi
    fi
}
printf '%s
#derive(Serialize)
enum E { A = 3; B = 7; }
#derive(Serialize)
struct S { e: E; n; }
fn main() { alloc_init(); var s: S; s.e = B; s.n = 2; var sb = str_builder_new(); S_to_json(&s, sb);
if (str_eq_cstr(str_builder_build(sb), "{\\"e\\":\\"B\\",\\"n\\":2}") != 1) { return 1; }
if (sizeof(S) != 16) { return 2; }
var d = "{\\"e\\":\\"B\\",\\"n\\":2}";
var q = S_from_json_str(d); var w = S_from_json(bayan_json_parse(str_from(d)));
if (q == 0 || w == 0) { return 3; }
if (load64(q) != 7 || load64(w) != 7) { return 4; }
return 42; }
var r = main(); syscall(SYS_EXIT, r);
' "$HDR" > "$T/h1.cyr"
hrow h1 "a two-variant derived enum field builds, is written and read back by name (6.7.20: refused)"
printf '%s
#derive(Serialize)
enum E { ONLY = 4; }
#derive(Serialize)
struct S { e: E; n; }
fn main() { alloc_init(); var s: S; s.e = 4; s.n = 2; var sb = str_builder_new(); S_to_json(&s, sb);
if (str_eq_cstr(str_builder_build(sb), "{\\"e\\":\\"ONLY\\",\\"n\\":2}") != 1) { return 1; }
var d = "{\\"e\\":\\"ONLY\\",\\"n\\":2}";
var q = S_from_json_str(d); var w = S_from_json(bayan_json_parse(str_from(d)));
if (q == 0 || w == 0) { return 3; }
if (load64(q) != 4 || load64(w) != 4) { return 4; }
return 42; }
var r = main(); syscall(SYS_EXIT, r);
' "$HDR" > "$T/h2.cyr"
hrow h2 "a one-variant derived enum field is written and read back by name, no E_from_json warning"
printf '%s
#derive(Serialize)
enum E { A = 3; B = 7; }
#derive(accessors)
struct S { e: E; n; }
fn main() { var s: S; s.e = B; s.n = 35; return S_n(&s) + S_e(&s); }
var r = main(); syscall(SYS_EXIT, r);
' "$HDR" > "$T/h3.cyr"
hrow h3 "accessors over a two-variant derived enum field: S_n reads offset 8 (6.7.20: refused)"
printf 'include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
#derive(Serialize)
enum DE { DA; DB; }
fn main() { alloc_init(); var sb = str_builder_new(); DE_to_json(DB, sb);
if (str_eq_cstr(str_builder_build(sb), "\\"DB\\"") == 1) { return 42; } return 1; }
var r = main(); syscall(SYS_EXIT, r);
' > "$T/h4.cyr"
build h4
if [ "$rc" -ne 0 ] || grep -q '^error' "$T/h4.err"; then bad "H: a derived enum without lib/result.cyr was refused: $(grep -m1 '^error' "$T/h4.err")"
elif [ "$(grep -c '^warning: undefined function' "$T/h4.err")" != 2 ]; then bad "H: a derived enum without lib/result.cyr: want the two Ok / Err warnings, got: $(grep '^warning' "$T/h4.err" | tr '\n' '|')"
else
    chmod +x "$T/h4.bin"; hrc=0; "$T/h4.bin" || hrc=$?
    if [ "$hrc" -eq 42 ]; then ok "H: a derived enum without lib/result.cyr builds (Ok / Err warned, as before) and writes by name"
    else bad "H: a derived enum without lib/result.cyr ran with $hrc, want 42"; fi
fi

printf 'include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
#derive(Serialize)
enum E1 { ONLY = 4; }
#derive(Serialize)
enum E2 { A = 3; B = 7; }
#derive(Serialize)
struct S { o: E1; e: E2; es: Vec<E2>; n; }
fn main() { alloc_init();
var q = S_from_json_str("{\\"o\\":\\"ONLY\\",\\"e\\":\\"B\\",\\"es\\":[\\"A\\",\\"X\\",\\"B\\"],\\"n\\":2}");
if (q == 0) { return 9; }
if (load64(q) != 4 || load64(q + 8) != 7 || load64(q + 24) != 2) { return 1; }
var es = load64(q + 16); if (vec_len(es) != 2) { return 2; }
if (vec_get(es, 0) != 3 || vec_get(es, 1) != 7) { return 3; }
return 42; }
var r = main(); syscall(SYS_EXIT, r);
' > "$T/h5.cyr"
build h5
if [ "$rc" -ne 0 ] || grep -q '^error' "$T/h5.err"; then bad "H: enum fields + a Vec<E> decoded without lib/result.cyr were refused: $(grep 'reachable call site\|^error' "$T/h5.err" | tr '\n' '|')"
elif grep -q 'reachable call site' "$T/h5.err"; then bad "H: enum fields + a Vec<E> decoded without lib/result.cyr: $(grep -m1 'reachable call site' "$T/h5.err")"
else
    chmod +x "$T/h5.bin"; hrc=0; "$T/h5.bin" || hrc=$?
    if [ "$hrc" -eq 42 ]; then ok "H: enum fields and a Vec<E> decode by name in a program without lib/result.cyr (no reachable Ok / Err)"
    else bad "H: enum fields + a Vec<E> decoded without lib/result.cyr ran with $hrc, want 42"; fi
fi

# --- I: a derive sees the types derived in the files included above it (6.7.21's a33) ---
# The included files sit in $T: an absolute include, permitted for these builds only.
ibuild() {   # <name> -> rc in $rc, stderr in $T/<name>.err
    rc=0
    CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1 "$CC" < "$T/$1.cyr" > "$T/$1.bin" 2> "$T/$1.err" || rc=$?
}
irun() {     # <name> -> the program's stdout in $out, its exit in $xrc
    chmod +x "$T/$1.bin"; xrc=0; out=$("$T/$1.bin") || xrc=$?
}
printf '#derive(Serialize)\nstruct In { x; y; }\n' > "$T/i_in.cyr"
printf '%s
include "%s/i_in.cyr"
#derive(Serialize)
struct Out { a; inn: In; b; }
fn main() { alloc_init(); var q = Out_from_json_str("{\\"a\\":1,\\"inn\\":{\\"x\\":2,\\"y\\":3},\\"b\\":4}");
if (q == 0) { return 9; } var sb = str_builder_new(); Out_to_json(q, sb);
if (str_eq_cstr(str_builder_build(sb), "{\\"a\\":1,\\"inn\\":{\\"x\\":2,\\"y\\":3},\\"b\\":4}") != 1) { return 1; }
if (sizeof(Out) != 32) { return 2; } return 38 + load64(q + 24); }
var r = main(); syscall(SYS_EXIT, r);
' "$HDR" "$T" > "$T/i1.cyr"
ibuild i1
if [ "$rc" -ne 0 ]; then bad "I: i1 the entry's struct over a struct derived in an included file was refused: $(grep -m1 '^error' "$T/i1.err")"
else
    irun i1
    if [ "$xrc" -eq 42 ]; then ok "I: i1 the entry's struct over a struct derived in an included file builds, sized 32, and decodes (6.7.20: refused by this backstop)"
    else bad "I: i1 ran with $xrc, want 42"; fi
fi
# i2 / i3: an enum derived after the struct, across files and one include deeper, and the one-file control: by name.
IMAIN='fn main() { alloc_init(); var t: T; t.f = FB; t.n = 3; var sb = str_builder_new(); T_to_json(&t, sb); str_println(str_builder_build(sb));
var q = T_from_json_str("{\"f\":\"FA\",\"n\":1}"); var w = T_from_json(bayan_json_parse(str_from("{\"f\":\"FB\",\"n\":1}")));
if (q == 0 || w == 0) { return 1; } return load64(q) + 10 * load64(w); }
var r = main(); syscall(SYS_EXIT, r);'
printf '%s\n#derive(Serialize)\nstruct T { f: F; n; }\n#derive(Serialize)\nenum F { FA = 3; FB = 7; }\n%s\n' "$HDR" "$IMAIN" > "$T/i_one.cyr"
printf '#derive(Serialize)\nenum F { FA = 3; FB = 7; }\n' > "$T/i_f.cyr"
printf '%s\n#derive(Serialize)\nstruct T { f: F; n; }\ninclude "%s/i_f.cyr"\n%s\n' "$HDR" "$T" "$IMAIN" > "$T/i2.cyr"
printf '#derive(Serialize)\nstruct T { f: F; n; }\n' > "$T/i_t.cyr"
printf 'include "%s/i_t.cyr"\n#derive(Serialize)\nenum F { FA = 3; FB = 7; }\n' "$T" > "$T/i_mid.cyr"
printf '%s\ninclude "%s/i_mid.cyr"\n%s\n' "$HDR" "$T" "$IMAIN" > "$T/i3.cyr"
for n in i_one i2 i3; do
    case $n in
        i_one) what="an enum derived below the struct in one file" ;;
        i2) what="an enum derived in a file included after the struct" ;;
        *) what="an enum derived after the include of the struct's file, one include deeper" ;;
    esac
    ibuild "$n"
    if [ "$rc" -ne 0 ]; then bad "I: $n $what was refused: $(grep '^error\|reachable call site' "$T/$n.err" | tr '\n' '|')"; continue; fi
    if grep -q '^warning' "$T/$n.err"; then bad "I: $n $what warned: $(grep '^warning' "$T/$n.err" | tr '\n' '|')"; continue; fi
    irun "$n"
    if [ "$out" != '{"f":"FB","n":3}' ] || [ "$xrc" -ne 73 ]; then bad "I: $n $what wrote '$out' and decoded $xrc, want '{\"f\":\"FB\",\"n\":3}' and 73 (3 + 10 * 7)"
    else ok "I: $n $what is written and read by name ('$out', both decoders), no warning"; fi
done
# i4: a nested struct derived after the struct — the parser's refusal at the struct's line, in one file and across.
printf '%s\n#derive(Serialize)\nstruct Out { a; inn: In; b; }\n#derive(Serialize)\nstruct In { x; y; }\nvar r = 0;\n' "$HDR" > "$T/i4a.cyr"
printf '%s\n#derive(Serialize)\nstruct Out { a; inn: In; b; }\ninclude "%s/i_in.cyr"\nvar r = 0;\n' "$HDR" "$T" > "$T/i4b.cyr"
ibuild i4a; e1=$(grep -m1 '^error' "$T/i4a.err"); r1=$rc
ibuild i4b; e2=$(grep -m1 '^error' "$T/i4b.err"); r2=$rc
want_line=$(grep -n '^struct Out' "$T/i4b.cyr" | cut -d: -f1)
if [ "$r1" -eq 0 ] || [ "$r2" -eq 0 ]; then bad "I: i4 a nested struct derived after the struct BUILT (one file rc $r1, across files rc $r2)"
elif [ "$e1" != "$e2" ]; then bad "I: i4 across files '$e2', one file '$e1'"
elif ! printf '%s' "$e2" | grep -q "^error:<source>:$want_line:.*declared after its use"; then bad "I: i4 not the parser's refusal at line $want_line: $e2"
else ok "I: i4 a nested struct derived after the struct is refused at its line ($want_line), across files as in one file"; fi
# i5: the lines of a derive that waited for the include walk (every derive after an `include` that read a file).
printf '%s\n\n#derive(Serialize)\nstruct T {\n    a;\n    b = ;\n}\nvar r = 0;\n' "$HDR" > "$T/i5a.cyr"
printf '%s\n#derive(Serialize)\nstruct T { a; b; }\n\nfn main(): i64 { return undefined_thing; }\nvar r = main();\n' "$HDR" > "$T/i5b.cyr"
printf '%s\nstruct Inner { a; b; }\n#derive(Serialize)\nstruct Outer\n{\n    x: Inner;\n    y;\n}\nvar r = 0;\n' "$HDR" > "$T/i5c.cyr"
ibuild i5a; la=$(grep -n '^    b = ;' "$T/i5a.cyr" | cut -d: -f1)
ibuild i5b; lb=$(grep -n 'undefined_thing' "$T/i5b.cyr" | cut -d: -f1)
ibuild i5c; lc=$(grep -n '^}' "$T/i5c.cyr" | head -1 | cut -d: -f1)
if ! grep -q "^error:<source>:$la:7: expected identifier" "$T/i5a.err"; then bad "I: i5 an error inside the waiting derive's body is not at $la:7: $(grep -m1 '^error' "$T/i5a.err")"
elif ! grep -q "^error:<source>:$lb:25: undefined variable 'undefined_thing'" "$T/i5b.err"; then bad "I: i5 an error after the waiting derive is not at $lb:25: $(grep -m1 '^error' "$T/i5b.err")"
elif ! grep -q "^error:<source>:$lc:2: #assert failed: #derive: $MSG" "$T/i5c.err"; then bad "I: i5 the backstop of a waiting K&R struct is not at its } line $lc: $(grep -m1 '^error' "$T/i5c.err")"
else ok "I: i5 a derive that waited for the include walk keeps its lines: errors at $la:7, $lb:25, the backstop at $lc:2"; fi
# i6: the include-nesting cap counts include walks; the walk that expands the derives is not one (a41).
ichain() {   # <depth> -> $T/ch<depth>.cyr: an entry over an include chain <depth> files deep, a `#derive` in the deepest
    k=1
    while [ "$k" -lt "$1" ]; do
        printf 'include "%s/ch%s_%s.cyr"\n' "$T" "$1" $((k + 1)) > "$T/ch$1_$k.cyr"
        k=$((k + 1))
    done
    printf '#derive(accessors)\nstruct Dp { a; b; }\nfn deep() { var d: Dp; Dp_set_b(&d, 7); return Dp_b(&d); }\n' > "$T/ch$1_$1.cyr"
    printf 'include "lib/syscalls.cyr"\ninclude "%s/ch%s_1.cyr"\nvar r = deep(); syscall(SYS_EXIT, r);\n' "$T" "$1" > "$T/ch$1.cyr"
}
ichain 16; ichain 17
ibuild ch16; r16=$rc
ibuild ch17; r17=$rc
if [ "$r16" -ne 0 ]; then bad "I: i6 a 16-deep include chain with a #derive in its deepest file was refused: $(grep -m1 '^error' "$T/ch16.err")"
else
    irun ch16
    if [ "$xrc" -ne 7 ]; then bad "I: i6 the 16-deep chain's accessors ran with $xrc, want 7"
    elif [ "$r17" -eq 0 ]; then bad "I: i6 a 17-deep include chain BUILT (the cap is 16 include levels)"
    elif ! grep -q '^error: preprocessor include nesting exceeded 16 levels$' "$T/ch17.err"; then bad "I: i6 the 17-deep chain was not refused by the cap: $(grep -m1 '^error' "$T/ch17.err")"
    else ok "I: i6 a 16-deep include chain with a #derive in its deepest file builds and runs (7); 17 deep is refused by the cap"; fi
fi
# i7: a plain derive the derive refuses is refused in the expansion walk (a41): after a later line's preprocessor error,
# and not at all when a later include cannot be opened (that ends the build first).
VMSG='error: #derive Vec<Str> field is not supported'
printf '#derive(Serialize)\nstruct T { s: Vec<Str>; n; }\n#else\nvar r = 0;\n' > "$T/i7a.cyr"
printf '#derive(Serialize)\nstruct T { s: Vec<Str>; n; }\ninclude "%s/no_such_file.cyr"\nvar r = 0;\n' "$T" > "$T/i7b.cyr"
ibuild i7a; ra=$rc; ea=$(grep '^error' "$T/i7a.err" | tr '\n' '|')
ibuild i7b; rb=$rc; eb=$(grep '^error' "$T/i7b.err" | tr '\n' '|')
want_a="error:<source>:3:1: #else without a matching #if / #ifdef / #ifndef / #ifplat|$VMSG"
want_b="error: cannot open include file: $T/no_such_file.cyr|"
if [ "$ra" -eq 0 ] || [ "${ea#"$want_a"}" = "$ea" ]; then bad "I: i7 a refused derive above a stray #else: rc $ra, '$ea', want the #else error, then the derive's"
elif [ "$rb" -eq 0 ] || [ "$eb" != "$want_b" ]; then bad "I: i7 a refused derive above an include that cannot be opened: rc $rb, '$eb', want '$want_b' alone"
else ok "I: i7 a refused plain derive is refused in the expansion walk: after a later line's #else error, and not past an include that cannot be opened"; fi

if [ "$fails" -ne 0 ]; then echo "FAIL: derive_layout_backstop — $fails axis(es) red"; exit 1; fi
echo "PASS: derive_layout_backstop — a derive/parser layout disagreement fails the build (A-B), agreement does not (C), declarations after a derive still parse (D), a parse error is not buried (E), and is the one error of every struct that holds the refused one (K), a derived name redefined with a different layout is refused by name (F), one with the same names and offsets still builds (G), a derived enum field builds at any number of variants and decodes by name (H), and a derive sees the types derived in the files included above it, an enum derived below it by name, the include-nesting cap counts include walks only, and a refused derive is refused in the expansion walk (I)"
