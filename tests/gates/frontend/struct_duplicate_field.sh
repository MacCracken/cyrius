#!/bin/sh
# tests/gates/frontend/struct_duplicate_field.sh — 6.7.20's D6 (the user, 2026-12-12: "warn if not --strict; fail if
# strict"), with 6.7.20's a1.
#
# A STRUCT OR UNION DECLARING ONE FIELD NAME TWICE IS REPORTED, as a fn defined twice is: a WARNING naming the field
# and both positions, an ERROR under `--strict` (`cycc --strict`, `cyrius build --strict`, `[build] strict = true`),
# refused by name at the second declaration. Through 6.7.19 `struct D { x; x; }` compiled silently, `--strict` too:
# 16 bytes, `d.x` the first field, and `#derive(Serialize)`'s two decoders disagreeing on the second (the filed repro
# printed 5 then 0, its pairs form 5 then 5). The layout is unchanged and a name reaches the FIRST field (a1) — the
# derive half (both decoders, the writer, the accessors) is tests/tcyr/derive/derive_duplicate_field.tcyr, the API
# surface's mirror tests/gates/toolchain/api_surface_derive_matches_emitter.sh axis 8.
# (issues/archived/2026-12-11-struct-duplicate-field-name-compiles.md)
#
# Axis 1 (the compiler forks, built from THIS tree's src/: x86_64, the aarch64 cross, the Windows PE cross, cx — the
#   messages, rc and exit codes): S1/S2 struct default / --strict (the exact line, both positions; `d.x` at offset 0,
#   exit 250 = 9*10 + 0 + sizeof 16 * 10); U1/U2 a union; G1/G2 a generic struct with two instances, reported ONCE,
#   at the definition; T1 three declarations of a name (two reports, each naming the first); A1 the field arms
#   (`Vec<T>`, a tuple, `*T`, a typed scalar, untyped) declaring a name again; L1 a body over several lines in an
#   included file (the file and each line); N1-N3 controls: no duplicate, one name in two structs, `x` beside `xx`,
#   silent in both modes; E1 a field token that is not a name (`struct D { 5; 5; }`): its "expected identifier" alone,
#   no duplicate report from the two numbers' values read as names.
# Axis 2 (the filed repro VERBATIM, x86): the decided default — one warning, `5` then `0`; its pairs form `5` then `0`
#   (6.7.19: `5` `5`); --strict refuses it, nothing written.
# Axis 3 (cyrius build, a throwaway CYRIUS_HOME): the default warns and builds; `cyrius build --strict` and
#   `[build] strict = true` refuse it, nothing written.
# Axis 4 (the seed-built gen1, cybs's compile of src/main.cyr): a 48-field `#derive(accessors)` struct, distinct (C1)
#   and with a duplicate at field 40 (C2), compiles byte-identically to cycc — the derive's shadow table is sized for
#   cybs too (6.7.20 fe review fix).
#
# MUTATIONS (6.7.20, measured): `_sfield_dup` returning 0 at its top -> RED 48 rows (every row but the controls and E1);
# its `_sname_minted` early return deleted -> RED G1 / G2 on the four forks (the instance `Box$i32` reported too);
# `_strict_mode` read as 0 there -> RED 21 rows (S2 U2 G2 T1s on the four forks, R2, B2, B3); its `TOKTYP` guard
# deleted -> RED E1 / E1s on the four forks (`declares field 't' twice` after "expected identifier"); `_pp_dshadow`
# declared `[32]` (32 bytes under cybs) -> RED C1 / C2 (gen1's bytes differ; exit 80, want 87).
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT" || { echo "FAIL: struct_duplicate_field: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: struct_duplicate_field: no compiler at $CC"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: struct_duplicate_field: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0; ROWS=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }

# The compilers under test, from this tree's sources (reverting the fix turns the rows RED, whatever build/cycc is).
"$CC" < src/main.cyr > "$W/x86" 2> "$W/eb" || { echo "FAIL: struct_duplicate_field: src/main.cyr does not build"; sed -n 1,3p "$W/eb"; exit 1; }
chmod +x "$W/x86"
CC="$W/x86"   # it builds the rest
HERE=""
mkdir "$W/cc"
for d in $(drivers here=direct); do
    l=$(drv "$d" label)
    drv_cc "$d" "$W/cc" || { echo "FAIL: struct_duplicate_field: $DRV_WHY"; exit 1; }
    [ "$l" = x86 ] || ln -s "$W/cc/$d" "$W/$l"
    HERE="$HERE $l"
done

D="$W/c"; mkdir -p "$D"
w() { f=$1; shift; printf '%b' "$*" > "$D/$f"; }
w s.cyr   'struct D { x; x; }\nfn f(): i64 {\n    var b: i64[2];\n    b[0] = 0; b[1] = 0;\n    var d: *D = &b;\n    d.x = 9;\n    return b[0] * 10 + b[1] + sizeof(D) * 10;\n}\nsyscall(60, f());\n'
w u.cyr   'union U { x; y: i32; x: f64; }\nsyscall(60, sizeof(U));\n'
w g.cyr   'struct Box<T> { v: T; n; v: T; }\nfn f(): i64 { var b: Box<i32>; b.v = 7; var c: Box<i64>; c.v = 9; return b.v + c.v + sizeof(Box<i32>); }\nsyscall(60, f());\n'
w t.cyr   'struct D { x; y; x: i32; x: *u8; }\nsyscall(60, sizeof(D));\n'
w a.cyr   'struct P { a; b; }\nstruct D { x: Vec<i64>; t: (i64, i64); p: *P; t: i64; x; p: i32; }\nsyscall(60, sizeof(D));\n'
w inc.cyr '# a struct in an included file, its body over lines\nstruct L {\n    a;\n    b: i32;\n    a: f64;\n}\n'
w l.cyr   'include "inc.cyr"\nsyscall(60, sizeof(L));\n'
w n1.cyr  'struct D { x; y; }\nunion U { a; b: i32; }\nsyscall(60, sizeof(D) + sizeof(U));\n'
w n2.cyr  'struct A { x; }\nstruct B { x; y; }\nsyscall(60, sizeof(A) + sizeof(B));\n'
w n3.cyr  'struct D { x; xx; x1; }\nsyscall(60, sizeof(D));\n'
w e1.cyr  'struct D { 5; 5; }\nsyscall(60, 0);\n'

# run <compiler> <file> <flag or -> -> $RC, $W/e (diagnostics, the DCE note dropped), $EX (the program's exit, x86 only)
run() {
    c=$1; f=$2; fl=$3
    rm -f "$W/o"
    RC=0
    if [ "$fl" = - ]; then ( cd "$D" && "$W/$c" < "$f" > "$W/o" 2> "$W/e0" ) || RC=$?
    else ( cd "$D" && "$W/$c" "$fl" < "$f" > "$W/o" 2> "$W/e0" ) || RC=$?; fi
    if drv_wrote "$c" "$RC" "$W/o" "$W/e0" "$f $fl [$c]: the image"; then RC=0; fi
    grep -v '^note: ' "$W/e0" > "$W/e" || true
    EX=none
    if [ "$c" = x86 ] && [ "$RC" = 0 ]; then chmod +x "$W/o"; EX=0; "$W/o" > /dev/null 2>&1 || EX=$?; fi
}
# want <row> <want rc> <want exit or -> <want diagnostics, exactly>
want() {
    ROWS=$((ROWS + 1))
    printf '%b' "$4" > "$W/want"
    [ "$RC" = "$2" ] || { fail "$1 [$C]: rc $RC (want $2)"; sed 's/^/      /' "$W/e" | head -4; return; }
    if [ "$3" != - ] && [ "$EX" != none ] && [ "$EX" != "$3" ]; then fail "$1 [$C]: the program exited $EX (want $3)"; return; fi
    cmp -s "$W/want" "$W/e" || { fail "$1 [$C]: the diagnostics differ"; echo "      want:"; sed 's/^/        /' "$W/want"; echo "      got:"; sed 's/^/        /' "$W/e"; }
}
WS="— a name reaches the FIRST field"
ES=": under --strict a field name is declared once (rename one)"
x=$FAIL
for C in $HERE; do
    run $C s.cyr -;        want "S1 struct, default"  0 250 "warning:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12) $WS\n"
    run $C s.cyr --strict; want "S2 struct, --strict" 1 -   "error:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12)$ES\n"
    if [ "$RC" = 1 ] && [ -s "$W/o" ]; then fail "S2 [$C]: --strict refused it, but an output was written"; fi
    run $C u.cyr -;        want "U1 union, default"   0 8   "warning:<source>:1:22: union 'U' declares field 'x' twice (first at 1:11) $WS\n"
    run $C u.cyr --strict; want "U2 union, --strict"  1 -   "error:<source>:1:22: union 'U' declares field 'x' twice (first at 1:11)$ES\n"
    run $C g.cyr -;        want "G1 a generic struct, two instances: once, at the definition" 0 32 "warning:<source>:1:26: struct 'Box' declares field 'v' twice (first at 1:17) $WS\n"
    run $C g.cyr --strict; want "G2 ... --strict: once" 1 - "error:<source>:1:26: struct 'Box' declares field 'v' twice (first at 1:17)$ES\n"
    run $C t.cyr -;        want "T1 three declarations of a name" 0 28 "warning:<source>:1:18: struct 'D' declares field 'x' twice (first at 1:12) $WS\nwarning:<source>:1:26: struct 'D' declares field 'x' twice (first at 1:12) $WS\n"
    run $C t.cyr --strict; want "T1s ... --strict: two errors" 1 - "error:<source>:1:18: struct 'D' declares field 'x' twice (first at 1:12)$ES\nerror:<source>:1:26: struct 'D' declares field 'x' twice (first at 1:12)$ES\n"
    run $C a.cyr -;        want "A1 every field arm" 0 52 "warning:<source>:2:47: struct 'D' declares field 't' twice (first at 2:25) $WS\nwarning:<source>:2:55: struct 'D' declares field 'x' twice (first at 2:12) $WS\nwarning:<source>:2:58: struct 'D' declares field 'p' twice (first at 2:40) $WS\n"
    run $C l.cyr -;        want "L1 an included file, the body over lines" 0 20 "warning:inc.cyr:5:5: struct 'L' declares field 'a' twice (first at 3:5) $WS\n"
    E1="error:<source>:1:12: expected identifier, got number 5\n    struct D { 5; 5; }\n               ^\n"
    run $C e1.cyr -;        want "E1 a field that is not a name: its one error, no duplicate report" 1 - "$E1"
    run $C e1.cyr --strict; want "E1s ... --strict" 1 - "$E1"
    for n in n1 n2 n3; do
        run $C $n.cyr -;        want "${n} control, default" 0 - ""
        run $C $n.cyr --strict; want "${n} control, --strict" 0 - ""
    done
done
[ "$FAIL" = "$x" ] && echo "  ok axis 1:$HERE warn by default and refuse under --strict, naming the field and both positions; a generic struct once; the controls silent"

# ── axis 2: the filed repro, verbatim ─────────────────────────────────────────────────────
x=$FAIL
cat > "$W/repro.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/hashmap.cyr"
include "lib/result.cyr"
include "lib/fnptr.cyr"
include "lib/io.cyr"
include "lib/bayan.cyr"
#derive(Serialize)
struct D { x; x; }
alloc_init();
var d = D_from_json_str("{\"x\":5}");
fmt_int(load64(d)); fmt_int(load64(d + 8));
syscall(60, 0);
EOF
sed 's/^var d = D_from_json_str("{\\"x\\":5}");$/var d = D_from_json(bayan_json_parse(str_from("{\\"x\\":5}")));/' "$W/repro.cyr" > "$W/pairs.cyr"
grep -q 'D_from_json(bayan_json_parse' "$W/pairs.cyr" || { echo "FAIL: struct_duplicate_field: the pairs-form copy of the repro was not made"; exit 1; }
RW="warning:<source>:13:15: struct 'D' declares field 'x' twice (first at 13:12) $WS"
for f in repro pairs; do
    ROWS=$((ROWS + 1))
    RC=0; "$W/x86" < "$W/$f.cyr" > "$W/$f" 2> "$W/$f.err" || RC=$?
    [ "$RC" = 0 ] || { fail "R1 $f: rc $RC"; continue; }
    [ "$(grep -v '^note: ' "$W/$f.err")" = "$RW" ] || { fail "R1 $f: the warning differs"; sed 's/^/      /' "$W/$f.err"; }
    chmod +x "$W/$f"
    OUT=$("$W/$f" 2>&1) || true
    [ "$OUT" = 50 ] || fail "R1 $f: printed '$OUT' (want 50 — the first x 5, the second 0)"
done
ROWS=$((ROWS + 1))
rm -f "$W/rs"
RC=0; "$W/x86" --strict < "$W/repro.cyr" > "$W/rs" 2> "$W/rs.err" || RC=$?
[ "$RC" = 1 ] || fail "R2 the repro under --strict: rc $RC (want 1)"
grep -qxF "error:<source>:13:15: struct 'D' declares field 'x' twice (first at 13:12)$ES" "$W/rs.err" || { fail "R2: the --strict error is missing"; sed 's/^/      /' "$W/rs.err"; }
if [ -s "$W/rs" ]; then fail "R2: --strict refused it, but an output was written"; fi
[ "$FAIL" = "$x" ] && echo "  ok axis 2: the filed repro warns and prints 5 then 0, its pairs form 5 then 0; --strict refuses it"

# ── axis 3: cyrius build ──────────────────────────────────────────────────────────────────
x=$FAIL
"$W/x86" < cbt/cyrius.cyr > "$W/cyrius.bin" 2> "$W/cyrius.err" || { echo "FAIL: struct_duplicate_field: cbt/cyrius.cyr does not build"; tail -3 "$W/cyrius.err"; exit 1; }
PIN=$(cat VERSION)
mkdir -p "$W/bin" "$W/home/bin" "$W/home/versions/$PIN" "$W/rt" "$W/p/src"
cp "$W/cyrius.bin" "$W/bin/cyrius" && chmod +x "$W/bin/cyrius"
ln -s "$W/x86" "$W/home/bin/cycc"
cy() { env PATH="$W/bin:$PATH" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 TMPDIR="$W/rt" "$@"; }
printf '[package]\nname = "dupfield"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/dupfield"\n' "$PIN" > "$W/p/cyrius.cyml.orig"
printf 'struct D { x; x; }\nsyscall(60, sizeof(D));\n' > "$W/p/src/main.cyr"
BW="warning:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12) $WS"
BE="error:<source>:1:15: struct 'D' declares field 'x' twice (first at 1:12)$ES"
# bld <row> <manifest extra line or -> <want rc> <args...>
bld() {
    row=$1; extra=$2; wrc=$3; shift 3
    if [ "$extra" = - ]; then cp "$W/p/cyrius.cyml.orig" "$W/p/cyrius.cyml"
    else sed "s|^output = \"build/dupfield\"|output = \"build/dupfield\"\\n$extra|" "$W/p/cyrius.cyml.orig" > "$W/p/cyrius.cyml"; fi
    rm -rf "$W/p/build"
    RC=0; ( cd "$W/p" && cy cyrius build "$@" ) > "$W/b.out" 2>&1 || RC=$?
    ROWS=$((ROWS + 1))
    [ "$RC" = "$wrc" ] || { fail "$row: rc $RC (want $wrc)"; sed 's/^/      /' "$W/b.out" | head -5; return; }
    if [ "$wrc" = 0 ]; then
        grep -qF "$BW" "$W/b.out" || { fail "$row: the warning is missing"; sed 's/^/      /' "$W/b.out" | head -5; }
        [ -x "$W/p/build/dupfield" ] || fail "$row: no binary was written"
    else
        grep -qF "$BE" "$W/b.out" || { fail "$row: the --strict error is missing"; sed 's/^/      /' "$W/b.out" | head -5; }
        if [ -e "$W/p/build/dupfield" ]; then fail "$row: a binary was written"; fi
    fi
}
bld "B1 cyrius build (the default)" - 0
bld "B2 cyrius build --strict" - 1 --strict
bld "B3 [build] strict = true" "strict = true" 1
[ "$FAIL" = "$x" ] && echo "  ok axis 3: cyrius build warns and builds; --strict and [build] strict = true refuse it, nothing written"

# ── axis 4: the seed-built gen1 (cybs's compile of src/main.cyr) derives like cycc ─────────
# The derive's per-field shadow table (`_pp_dshadow`, src/frontend/lex/pp/serialize.cyr) holds one byte per field, up
# to 256. It was declared `[32]`: 256 bytes under cycc (a top-level array is N*8 bytes there) but 32 under cybs (N
# bytes), so in gen1 a derive past 32 fields wrote into the next globals — the `#define` flag table's count was zeroed
# and both flags were lost (exit 80, not 87). Measured (6.7.20 fe review fix): the table back at `[32]` -> C1 and C2
# RED. Each row: gen1's binary is byte-identical to cycc's, the diagnostics alike, and the exit.
x=$FAIL
[ -x bootstrap/asm ] || { echo "FAIL: struct_duplicate_field: bootstrap/asm (the seed) is missing — axis 4 cannot run"; exit 1; }
bootstrap/asm < bootstrap/cybs.cyr > "$W/cybs" 2> /dev/null || true
chmod +x "$W/cybs" 2> /dev/null || true
[ -s "$W/cybs" ] || { echo "FAIL: struct_duplicate_field: the seed did not assemble bootstrap/cybs.cyr"; exit 1; }
"$W/cybs" < src/main.cyr > "$W/gen1" 2> /dev/null || true
chmod +x "$W/gen1" 2> /dev/null || true
[ -s "$W/gen1" ] || { echo "FAIL: struct_duplicate_field: cybs produced no gen1 from src/main.cyr"; exit 1; }
# wide <file> <index of a duplicate of f3, or -1>: a 48-field `#derive(accessors)` struct, two `#define`s above it
wide() {
    { printf '#define FA\n#define FB\n#derive(accessors)\nstruct W {'
      i=0; while [ "$i" -lt 48 ]; do if [ "$i" = "$2" ]; then printf ' f3;'; else printf ' f%d;' "$i"; fi; i=$((i + 1)); done
      printf ' }\nvar A = 0;\nvar B = 0;\n#ifdef FA\nA = 3;\n#endif\n#ifdef FB\nB = 4;\n#endif\n'
      printf 'fn t(): i64 { var w: W; W_set_f3(&w, 30); W_set_f47(&w, 2); return A + B + w.f3 + W_f47(&w) + sizeof(W) / 8; }\n'
      printf 'syscall(60, t());\n'; } > "$D/$1"
}
wide c1.cyr -1
wide c2.cyr 40
# g1row <row> <file> <want exit> <want diagnostics, exactly>
g1row() {
    ROWS=$((ROWS + 1))
    RC=0; ( cd "$D" && "$W/gen1" < "$2" > "$W/g1o" 2> "$W/g1e" ) || RC=$?
    RC2=0; ( cd "$D" && "$W/x86" < "$2" > "$W/cco" 2> "$W/cce" ) || RC2=$?
    [ "$RC" = 0 ] && [ "$RC2" = 0 ] || { fail "$1: gen1 rc $RC, cycc rc $RC2 (want 0, 0)"; sed 's/^/      /' "$W/g1e" | head -3; return; }
    cmp -s "$W/g1o" "$W/cco" || fail "$1: gen1 and cycc emit different bytes"
    [ "$(grep -v '^note: ' "$W/g1e")" = "$4" ] || { fail "$1: gen1's diagnostics differ"; sed 's/^/      /' "$W/g1e"; }
    [ "$(grep -v '^note: ' "$W/cce")" = "$4" ] || { fail "$1: cycc's diagnostics differ"; sed 's/^/      /' "$W/cce"; }
    chmod +x "$W/g1o"; EX=0; "$W/g1o" > /dev/null 2>&1 || EX=$?
    [ "$EX" = "$3" ] || fail "$1: gen1's program exited $EX (want $3)"
}
g1row "C1 48 distinct fields, the #define flags survive the derive" c1.cyr 87 ""
g1row "C2 a duplicate at field 40, the warning and the first field" c2.cyr 87 \
    "warning:<source>:4:202: struct 'W' declares field 'f3' twice (first at 4:24) $WS"
[ "$FAIL" = "$x" ] && echo "  ok axis 4: the seed-built gen1 derives a 48-field struct byte-identically to cycc (the #define flags kept, a duplicate past field 32 the first)"

if [ "$FAIL" -ne 0 ]; then echo "FAIL: struct_duplicate_field — $FAIL of $ROWS rows red"; exit 1; fi
echo "PASS: struct_duplicate_field — $ROWS rows: a field name declared twice is a warning naming both positions, an error under --strict (cycc, cyrius build, [build] strict), on$HERE; a generic struct once; the filed repro's decoders agree on the first field$DRV_NOTYET_SAID"
exit 0
