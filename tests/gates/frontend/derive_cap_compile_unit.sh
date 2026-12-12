#!/bin/sh
# tests/gates/frontend/derive_cap_compile_unit.sh — 6.7.19
#
# The `#derive` registration tables grow; the compile unit has no 512 cap.
#
# THE DEFECT (issues/archived/2026-12-04-derive-cap-is-per-compile-unit-and-dhvani-fills-it.md). Every
# `#derive` registers its declaration (accessors, Serialize, Deserialize, an enum's codec) in six
# preprocessor tables (sizes, names, layouts, the enum flag, the codec flag, the families), and the
# tables hold the WHOLE compile unit: the entry file, the `[deps] stdlib` prepend and every vendored
# dependency bundle. They were allocated once at 512 and the 513th registration was refused with
# `error: too many #derive structs in one file (max 512)` — "one file" while counting every file.
# jalwa's dependency stack reached 524 (dhvani 2.11.2 and its siblings bring 478). The tables now
# double when full (PP_DERIVE_GROW), copying the registrations so far.
#
# Rows (each compiled from the tree root with the stdlib includes `cyrius build` would prepend):
#   R  the filed repro's generator, 512 (control) and 513 `#derive(accessors)` structs: builds, `ok`.
#   S  900 accessor structs split across the entry file and an included file (the per-compile-unit
#      shape): the accessors of #1 and #900 answer, and each reaches its own field.
#   C  registration #1 is a Serialize struct nested in one registered at #602, past the first growth:
#      its size and its codec flag are read from the COPIED tables — sizeof(Out) and both decoders'
#      round-trip of the nested document.
#   E  1,000 struct derives + 600 enum derives = 1,600 registrations (two doublings): the first and
#      last struct accessors and the first and last enum codecs.
#
# Mutations (2026-12-11): the pre-fix tree (the 512 refusal) -> R513, S, C, E RED (`too many #derive
# structs`); `_pp_dgrow` copying nothing (a scratch tree rebuilt with that one change) -> C RED (exit 4:
# In's name is gone from the grown table, so Out's decoder skips the nested object and the re-encode
# differs).
set -u
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { printf "  SKIP: derive_cap_compile_unit — %s not built\n" "$CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: derive_cap_compile_unit: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
cd "$ROOT"   # `include "lib/..."` resolves against the tree
export CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1   # row S includes its second file from $T
fail=0
n=0

# the filed repro's `[deps] stdlib`, as `cyrius build` prepends it
pre() { for m in string fmt alloc vec str syscalls io result; do printf 'include "lib/%s.cyr"\n' "$m"; done; }

# build <row> <src> -> compiles $T/<row>.cyr; then runs it; prints the FAIL line, returns 1 on any failure
build() {
    r=$1
    rc=0; "$CC" < "$T/$r.cyr" > "$T/$r.bin" 2> "$T/$r.err" || rc=$?
    n=$((n + 1))
    if [ "$rc" != 0 ]; then
        echo "  FAIL: derive_cap_compile_unit — $r: compile rc=$rc: $(grep -m1 '^error' "$T/$r.err" || head -1 "$T/$r.err")"
        fail=1; return 1
    fi
    chmod +x "$T/$r.bin"
    xrc=0; out=$("$T/$r.bin" 2>&1) || xrc=$?
    if [ "$xrc" != 0 ] || [ "$out" != ok ]; then
        echo "  FAIL: derive_cap_compile_unit — $r: exit $xrc, output [$out] (want 0, [ok])"
        fail=1; return 1
    fi
    return 0
}

# ── R: the filed repro's generator (src/main.cyr), stdlib prepended ──────────────────────
gen() {
    pre
    i=1; while [ "$i" -le "$1" ]; do printf '#derive(accessors)\nstruct S%d {\n    a: i64;\n}\n' "$i"; i=$((i + 1)); done
    printf 'fn main() { alloc_init(); println("ok"); return 0; }\nvar r = main();\nsyscall(SYS_EXIT, r);\n'
}
gen 512 > "$T/R512.cyr"; build R512
gen 513 > "$T/R513.cyr"; build R513

# ── S: 900 registrations split across the entry file and an included file ────────────────
acc() { i=$1; while [ "$i" -le "$2" ]; do printf '#derive(accessors)\nstruct S%d {\n    a: i64;\n    b%d: i64;\n}\n' "$i" "$i"; i=$((i + 1)); done; }
acc 451 900 > "$T/S_part.cyr"
{
    pre
    acc 1 450
    printf 'include "%s/S_part.cyr"\n' "$T"
    cat <<'EOF'
fn main() {
    alloc_init();
    var p = alloc(16);
    S1_set_a(p, 7); S1_set_b1(p, 11);
    if (S1_a(p) != 7) { return 1; }
    if (S1_b1(p) != 11) { return 2; }
    S900_set_b900(p, 22);
    if (S900_b900(p) != 22) { return 3; }
    if (S1_b1(p) != 22) { return 4; }
    if (S900_a(p) != 7) { return 5; }
    if (S450_b450(p) != 22) { return 6; }
    if (S451_b451(p) != 22) { return 7; }
    println("ok");
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
} > "$T/S.cyr"
build S

# ── C: a registration made before the first growth, read after it ────────────────────────
{
    pre
    printf 'include "lib/bayan.cyr"\n'
    printf '#derive(Serialize)\nstruct In { x: i32; y: i32; }\n'
    acc 1 600
    printf '#derive(Serialize)\nstruct Out { a: i64; inn: In; b: i64; }\n'
    cat <<'EOF'
fn back(o, doc) {
    if (o == 0) { return 0; }
    var sb = str_builder_new();
    Out_to_json(o, sb);
    return str_eq_cstr(str_builder_build(sb), doc);
}
fn main() {
    alloc_init();
    if (sizeof(Out) != 24) { return 1; }
    var doc = "{\"a\":1,\"inn\":{\"x\":2,\"y\":-3},\"b\":4}";
    var o = Out_from_json_str(doc);
    if (o == 0) { return 2; }
    if (load64(o + 16) != 4) { return 3; }
    if (back(o, doc) != 1) { return 4; }
    if (back(Out_from_json(bayan_json_parse(str_from(doc))), doc) != 1) { return 5; }
    println("ok");
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
} > "$T/C.cyr"
build C

# ── E: 1,600 registrations, two doublings ────────────────────────────────────────────────
{
    pre
    acc 1 1000
    i=1; while [ "$i" -le 600 ]; do printf '#derive(Serialize)\nenum E%d { A%d = 1; B%d = %d; }\n' "$i" "$i" "$i" $((i + 1)); i=$((i + 1)); done
    cat <<'EOF'
fn main() {
    alloc_init();
    var p = alloc(16);
    S1_set_b1(p, 11); S1000_set_b1000(p, 22);
    if (S1_b1(p) != 22) { return 1; }
    S1_set_a(p, 5);
    if (S1000_a(p) != 5) { return 2; }
    var sb = str_builder_new();
    E600_to_json(601, sb);
    if (str_eq_cstr(str_builder_build(sb), "\"B600\"") != 1) { return 3; }
    var t, v = E1_from_json_str("\"B1\"");
    if (is_ok(t) != 1) { return 4; }
    if (v != 2) { return 5; }
    var t2, v2 = E600_from_json_str("\"A600\"");
    if (is_ok(t2) != 1) { return 6; }
    if (v2 != 1) { return 7; }
    println("ok");
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
} > "$T/E.cyr"
build E

[ "$fail" = 0 ] && echo "  PASS: derive_cap_compile_unit — $n rows: 513 registrations build (512 was the cap), 900 across two files answer, a registration made before a growth reads back after it, 1,600 cross two doublings"
exit $fail
