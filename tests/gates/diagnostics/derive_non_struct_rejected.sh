#!/bin/sh
# v6.5.30/.31 — `#derive(...)` must handle each declaration kind DELIBERATELY: generate a codec
# for a struct, generate a codec for an enum, and reject anything else loudly.
#
# ⚠ v6.5.31 INVERTED the enum rows. `.30` shipped the loud rejection because the wire shape was
# an open contract decision; the maintainer settled it (name string + Result) and `.31` ships
# the generation, so "an enum is rejected" became "an enum WORKS". The rejection rows now cover
# the residual case — a declaration that is neither struct nor enum — which is what the
# diagnostic still exists for.
#
# ⛔ THE DEFECT. `PP_PARSE_STRUCT_DEF` skipped `ip + 7` — the width of `"struct "` — with no
# check that the keyword WAS `struct`. On `enum probe_e { ... }` it skipped `"enum pr"` and
# read the name as `obe_e`, which is where ranga's long-recorded "misnamed, crashing codec"
# symptom came from. By 6.5.27 the downstream emit produced nothing at all, so
# `#derive(Serialize)` above an enum compiled **rc=0, no diagnostic, no codec** — the caller
# found out as `undefined function <name>_to_json` at link time, possibly long after writing
# the derive, and only if the codec was ever actually called. ranga hand-writes four enum
# codecs because of this.
#
# ⚠ WHY A GATE. The old behaviour was rc=0 with clean output, so no `.tcyr` could see it: a
# test that compiles and exits 0 is indistinguishable from a test whose derive worked. The
# assertion has to be on the DIAGNOSTIC and the EXIT CODE of a compile that must fail.
#
# The filing ranks the outcomes — support it, else reject loudly, else warn — and says
# rejecting "would be strictly better than the current silence, even if enum support never
# lands". Enum support is a separate feature (a name<->value codec plus the parse direction)
# whose JSON shape is a maintainer design call; this gate covers the end of the silence.
#
# mutant: both_named src/frontend/lex/pp/derive.cyr PP_DVCONST "if (_pp_dlocal(_pp_dsn) == 1) {" => "if (_pp_dlocal(_pp_dsn) == 2) {" -> "axis 9"
# mutant: unread_is_empty src/frontend/lex/pp/serialize.cyr PP_DERIVE_SERIALIZE_BODY "    if (field_count + _pp_dfull == 0) { return op; }" => "" -> "axis 8"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
# 6.6.8: honour $CYCC like the gates that can be pointed at a candidate compiler without
# overwriting build/cycc. CHANGELOG [6.6.8]
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: build/cycc missing"; exit 77; }
cd "$ROOT"
T=$(mktemp --suffix=.cyr) && [ -f "$T" ] || { echo "FAIL: derive_non_struct_rejected: mktemp --suffix=.cyr failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
O=$(mktemp) && [ -f "$O" ] || { echo "FAIL: derive_non_struct_rejected: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
E=$(mktemp) && [ -f "$E" ] || { echo "FAIL: derive_non_struct_rejected: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -f "$T" "$O" "$E"' EXIT
fail=0
# Never merge stderr into the binary stream.
build() { rc=0; "$CC" < "$T" > "$O" 2>"$E" || rc=$?; }

# --- axis 1 (v6.5.31): #derive(Serialize) on an enum GENERATES a working codec ---
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/result.cyr"
#derive(Serialize)
enum probe_e { PE_ONE = 0; PE_TWO = 1; }
fn main(): i64 {
    var sb = str_builder_new();
    probe_e_to_json(PE_TWO, sb);
    var s = str_builder_build(sb);
    if (streq(str_data(s), "\"PE_TWO\"") == 0) { return 3; }
    var r_t, r = probe_e_from_json_str("\"PE_ONE\"");
    if (is_ok(r_t) == 0) { return 4; }
    if (result_unwrap(r_t, r) != PE_ONE) { return 5; }
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
if [ "$rc" -ne 0 ]; then
    echo "  FAIL axis 1: #derive(Serialize) on an enum did not build (rc=$rc)"
    grep -m2 '^error' "$E" | sed 's/^/      /' || true
    fail=1
else
    chmod +x "$O" 2>/dev/null || true
    erc=0
    "$O" >/dev/null 2>&1 || erc=$?
    if [ "$erc" -ne 0 ]; then
        echo "  FAIL axis 1: the generated enum codec is wrong (probe exit $erc: 3=to_json, 4=parse Err, 5=wrong value)"
        fail=1
    else
        echo "  ok axis 1: an enum derive generates a working name-string codec pair"
    fi
fi

# --- axis 2 (ANTI-VACUOUS for axis 1): a bare #derive(Deserialize) must ALSO emit ---
# Before .31 this emitted NOTHING — on structs as well as enums — because the codec body was
# only reached when `Serialize` happened to be stacked. Axis 1 alone would not notice.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/result.cyr"
#derive(Deserialize)
enum bare_e { BE_A = 7; BE_B = 8; }
fn main(): i64 {
    var r_t, r = bare_e_from_json_str("\"BE_B\"");
    if (is_ok(r_t) == 0) { return 3; }
    if (result_unwrap(r_t, r) != 8) { return 4; }
    return 0;
}
var ec = main();
syscall(60, ec);
EOF
build
if [ "$rc" -ne 0 ]; then
    echo "  FAIL axis 2 (anti-vacuous): a bare #derive(Deserialize) on an enum did not build (rc=$rc)"
    fail=1
else
    chmod +x "$O" 2>/dev/null || true
    erc=0
    "$O" >/dev/null 2>&1 || erc=$?
    if [ "$erc" -ne 0 ]; then
        echo "  FAIL axis 2 (anti-vacuous): bare #derive(Deserialize) emitted no usable codec (exit $erc)"
        fail=1
    else
        echo "  ok axis 2: a bare #derive(Deserialize) emits a usable codec"
    fi
fi

# --- axis 3: a declaration that is NEITHER struct nor enum is still rejected, loudly ---
# This is what the .30 diagnostic still exists for, and it must not have been widened away
# while adding the enum arm.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
#derive(Serialize)
fn not_a_type(): i64 { return 0; }
syscall(60, 0);
EOF
build
if [ "$rc" -eq 0 ]; then
    echo "  FAIL axis 3: #derive on a fn compiled rc=0 — the silent no-op is back for non-struct, non-enum"
    fail=1
elif grep -q "derive" "$E"; then
    echo "  ok axis 3: a derive on a non-struct, non-enum declaration is rejected and says so"
else
    echo "  FAIL axis 3: rejected but the diagnostic does not mention 'derive': $(head -c 160 "$E")"
    fail=1
fi

# --- axis 4 (ANTI-VACUOUS): a #derive on a real STRUCT must still work ---
# Axes 1-3 assert a rejection; deleting derive support outright, or rejecting every derive,
# would satisfy all three. This is the row that keeps the feature alive.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/str.cyr"
include "lib/vec.cyr"
include "lib/fmt.cyr"
include "lib/bayan.cyr"
#derive(Serialize)
struct ok_s { a; b; }
fn main(): i64 {
    # The generated codec is the documented 2-arg composable form,
    # `Name_to_json(ptr, sb)` — it writes into the caller's builder rather than returning a
    # string. (First draft of this axis called it with one arg and failed against correct
    # code, which is the kind of test bug that reads as a regression.)
    var v: ok_s = 0;
    var sb = str_builder_new();
    ok_s_to_json(&v, sb);
    return 0;
}
var e = main();
syscall(60, e);
EOF
build
if [ "$rc" -ne 0 ]; then
    echo "  FAIL axis 4 (anti-vacuous): #derive(Serialize) on a STRUCT no longer works (rc=$rc) — the rejection is too broad"
    grep -m2 '^error' "$E" | sed 's/^/      /' || true
    fail=1
else
    echo "  ok axis 4: #derive(Serialize) on a struct still generates a callable codec"
fi

# --- axis 5 (ANTI-VACUOUS, narrower): a struct derive with NO call must still be rc=0 ---
# Guards against a rejection that fires on the directive rather than on the declaration kind.
cat > "$T" <<'EOF'
include "lib/syscalls.cyr"
#derive(Serialize)
struct bare_s { a; b; }
syscall(60, 0);
EOF
build
if [ "$rc" -ne 0 ]; then
    echo "  FAIL axis 5 (anti-vacuous): a bare struct derive was rejected (rc=$rc)"
    fail=1
else
    echo "  ok axis 5: a struct derive with no call site compiles clean"
fi

# --- axis 6 (6.6.7): an enum with a PAYLOAD variant is rejected loudly, not miscoded ---
# The name codec compares a value against each member's constant; a constructor variant has no
# such constant. Once the 6.6.7 body walk read `Circle(r)` as the name `Circle`, the codec
# compiled clean and wrote `null` for every Circle — the byte scan before it had kept
# `Circle(r)` and failed to compile only by accident. Both a payload and a nullary `None()`.
for body in 'enum shape_e { Circle(r); Sq(s); }' 'enum opt_e { None(); Some(v); }'; do
    printf 'include "lib/syscalls.cyr"\n#derive(Serialize)\n%s\nsyscall(60, 0);\n' "$body" > "$T"
    build
    if [ "$rc" -eq 0 ]; then
        echo "  FAIL axis 6: #derive(Serialize) on '$body' compiled rc=0 — a payload variant is silently miscoded"
        fail=1
    elif grep -q "payload" "$E"; then
        echo "  ok axis 6: a payload enum derive is refused and says why ($body)"
    else
        echo "  FAIL axis 6: rejected, but not for the payload: $(head -c 160 "$E")"
        fail=1
    fi
done

# --- axis 7 (6.7.19): a Vec<Str> field is refused by name, and the message states it plainly ---
# It said "not yet supported", a deferral nothing tracks (cyrlint counted it in serialize.cyr);
# the refusal itself is unchanged. CHANGELOG [6.7.19]
printf 'include "lib/syscalls.cyr"\n#derive(Serialize)\nstruct vs_t { a: i64; xs: Vec<Str>; }\nsyscall(60, 0);\n' > "$T"
build
if [ "$rc" -eq 0 ]; then
    echo "  FAIL axis 7: a #derive(Serialize) struct with a Vec<Str> field compiled rc=0"
    fail=1
elif grep -q 'error: #derive Vec<Str> field is not supported (use Vec<int>/Vec<f64>/Vec<#derive-struct>)$' "$E" \
    && ! grep -q 'not yet' "$E"; then
    echo "  ok axis 7: a Vec<Str> field is refused, its message whole and with no 'not yet'"
else
    echo "  FAIL axis 7: the Vec<Str> refusal's message: $(head -c 160 "$E")"
    fail=1
fi

# --- axis 8 (6.7.19): a codec derive on a struct with NO fields is refused by name ---
# An empty struct has no JSON codec (`T_to_json` opens its `{` with the first field's name; a decoder's struct is
# `alloc(0)`, 0). Through 6.7.18 the build failed on the scanner's dangling `else` (`unexpected else`, naming nothing
# about the derive); 6.7.19's key lookup (the jumpcap unit) let it build into codecs that wrote `}` and decoded to 0.
# Every entry and stacking order that emits the codecs, either brace spelling; the message whole, never `unexpected
# else`. MUTATION (2026-12-11): the lane before its review fix (8bff00c00, no PP_DERIVE_NOFIELDS) -> RED 6 (each
# builds, rc 0); the integration head 78eb34daa -> RED 6 (each refused with `unexpected else`). CHANGELOG [6.7.19]
nf_msg='error: #derive(Serialize) / #derive(Deserialize) applies to a struct with fields; nf_t has none (its JSON codecs need at least one)'
# each spec: the directive lines, `|`, the declaration (`\n` a line break, expanded by printf's %b)
for spec in '#derive(Serialize)|struct nf_t { }' '#derive(Deserialize)|struct nf_t { }' \
    '#derive(Serialize)|struct nf_t {}' '#derive(Serialize)\n#derive(accessors)|struct nf_t { }' \
    '#derive(accessors)\n#derive(Deserialize)|struct nf_t { }' '#derive(Deserialize)|public struct nf_t {\n}'; do
    dv=${spec%%|*}; body=${spec#*|}
    printf 'include "lib/syscalls.cyr"\n%b\n%b\nsyscall(60, 0);\n' "$dv" "$body" > "$T"
    what=$(printf '%s %s' "$dv" "$body" | sed 's/\\n/ /g')
    build
    if [ "$rc" -eq 0 ]; then
        echo "  FAIL axis 8: '$what' compiled rc=0 — an empty struct's codecs write '}' and decode to 0"
        fail=1
    elif grep -qx "$nf_msg" "$E" && ! grep -q 'unexpected else' "$E"; then
        echo "  ok axis 8: '$what' is refused by name"
    else
        echo "  FAIL axis 8: '$what' refused, but not by name: $(head -c 160 "$E")"
        fail=1
    fi
done
# ... and a body the field walk read nothing of is not an empty one: the parser's error alone, at its place, as without
# the derive. `struct nf_t { a; b;` said `nf_t has none`, and an unclosed enum's codec text was read as its members
# (`got reserved keyword 'pub'/'public'`, then a second error). CHANGELOG [6.7.23]
for spec in 'struct nf_t { a; b;|3:20: expected .}., got end of file' 'enum nf_t { NA; NB;|3:20: expected .}., got end of file' \
    'struct nf_t { 5; a; }|3:15: expected identifier, got number 5' 'enum nf_t { 5; NA; }|3:13: expected identifier, got number 5' \
    'struct nf_t {\n|3:14: expected .}., got end of file'; do
    body=${spec%%|*}; want=${spec#*|}
    for dv in '#derive(Serialize)' '#derive(Deserialize)'; do
        printf 'include "lib/syscalls.cyr"\n%b\n%b' "$dv" "$body" > "$T"
        build
        if [ "$rc" -ne 0 ] && [ "$(grep -c '^error' "$E")" -eq 1 ] && grep -q "^error:<source>:$want" "$E"; then
            echo "  ok axis 8: '$dv $body' is the parser's error alone"
        else
            echo "  FAIL axis 8: '$dv $body' rc=$rc, want the parser's error alone at $want: $(grep '^error' "$E" | head -c 240)"
            fail=1
        fi
    done
done
# anti-vacuous: accessors alone on an empty struct emit nothing and still build
printf 'include "lib/syscalls.cyr"\n#derive(accessors)\nstruct nf_t { }\nsyscall(60, 0);\n' > "$T"
build
if [ "$rc" -ne 0 ]; then
    echo "  FAIL axis 8 (anti-vacuous): #derive(accessors) on an empty struct was refused (rc=$rc): $(head -c 160 "$E")"
    fail=1
else
    echo "  ok axis 8: #derive(accessors) alone on an empty struct still builds"
fi

# axis 9 - 6.7.23: an enum named as a codec's own parameter is (`sb`, `v`, `a`, `json`) with a variant named so too has no
# spelling of that variant the codec could write, and is refused by name; either one alone builds
# (tests/tcyr/derive/derive_enum_codec.tcyr has the variants). Through 6.7.22 it was written as another variant. CHANGELOG [6.7.23]
printf 'include "lib/syscalls.cyr"\n#derive(Serialize)\nenum sb { a; B; }\nsyscall(60, 0);\n' > "$T"
build
if [ "$rc" -ne 0 ] && [ "$(grep -c '^error' "$E")" -eq 1 ] && grep -qx "error:<source>:2:1: #derive: the enum 'sb' and its variant 'a' both have a name the derived codecs use themselves -- rename one of them" "$E"; then
    echo "  ok axis 9: an enum 'sb' with a variant 'a' is refused by name"
else
    echo "  FAIL axis 9: an enum 'sb' with a variant 'a': rc=$rc, $(head -c 200 "$E")"
    fail=1
fi
printf 'include "lib/syscalls.cyr"\n#derive(Serialize)\nenum sb { A; B; }\nsyscall(60, 0);\n' > "$T"
build
if [ "$rc" -ne 0 ]; then echo "  FAIL axis 9: an enum 'sb' with no such variant was refused: $(head -c 200 "$E")"; fail=1
else echo "  ok axis 9: an enum 'sb' with no such variant builds"; fi

[ "$fail" -eq 0 ] || { echo "FAIL: derive-declaration-kinds"; exit 1; }
echo "PASS: derive-declaration-kinds — struct and enum derives generate codecs; a payload enum and anything else is rejected loudly"
