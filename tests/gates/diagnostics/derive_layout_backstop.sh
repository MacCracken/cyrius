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
#
# Mutations: remove the backstop (6.6.7 bite 5's own V2) -> A and B build rc 0, RED. Emit it at
# top level after the struct -> C and D RED (`unexpected struct`). Arm it after a stopped walk
# -> E RED. Skip it for a redefined name (6.6.7-6.6.10) -> F RED. Compare the size only (the
# first 6.6.11 cut) -> the swapped-fields F row RED. Drop the size / name / offset comparison
# -> the narrower-last-field / swapped / moved F row RED. Refuse any second definition -> G RED.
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

if [ "$fails" -ne 0 ]; then echo "FAIL: derive_layout_backstop — $fails axis(es) red"; exit 1; fi
echo "PASS: derive_layout_backstop — a derive/parser layout disagreement fails the build (A-B), agreement does not (C), declarations after a derive still parse (D), a parse error is not buried (E), a derived name redefined with a different layout is refused by name (F), one with the same names and offsets still builds (G), and a derived enum field builds at any number of variants and decodes by name (H)"
