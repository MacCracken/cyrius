#!/bin/sh
# Gate: a named dep's THIN PROFILE of a package the consumer declares as a stdlib leaf is not
# vendored and not auto-included — the fold is the package, and the build succeeds on it alone
# (6.6.11, S2).
#
# THE DEFECT. bote declares the stdlib leaf `sigil` (the monolith fold) and depends on libro,
# whose `[deps.sigil]` is the thin `dist/sigil-mldsa.cyr` plus `src/{sha_ni,sha256,hex}.cyr`.
# The resolver vendored both into one unit — `_dep_refuse_stdlib_clobber` only caught an
# artifact named exactly `lib/sigil.cyr` — so the build carried 233 `duplicate fn` warnings
# while the two sigil versions matched, and FAILED (compiler exit 1, five arity errors) once the
# 6.6.10 fold moved to 3.13.4 while libro's thin profile stayed at 3.12.18.
#
# The fixture is libro-shaped and BUILDS (a resolve alone would not catch the second half — a
# file dropped from the vendor step but left in the auto-include list is a missing include):
#   thinsig/  package "sigil": dist/sigil-mldsa.cyr + src/hexz.cyr; the profile redefines the
#             fold's `sha256_bsig0` with a DIFFERENT ARITY (and a 0 result), as 3.12.18 vs
#             3.13.4 did
#   librox/   depends on [deps.sigil] = thinsig's two modules; dist/librox.cyr calls the fold's
#             `sha256_bsig0(1)` with the fold's arity (non-zero only from the fold)
#   consumer/ declares stdlib `sigil` (+ libro's stdlib list) and [deps.librox]
# Axes:
#   1. `cyrius deps` succeeds, names the kept fold, and vendors neither profile file
#      (lib/sigil-mldsa.cyr, lib/sigil_hexz.cyr); lib/sigil.cyr is the snapshot's.
#   2. `cyrius build` succeeds: no `duplicate fn`, no missing include, and the program runs.
#   3. a stale lib/sigil-mldsa.cyr from an earlier resolution is removed, not locked.
#   4. ANTI-VACUOUS: with `sigil` NOT declared as a stdlib leaf, the thin profile IS vendored.
#   5. (6.7.22) A PACKAGE MAY FOLD AS TWO FILES. lib/bayan.cyr carries no PDF since bayan 1.11.6 (D5);
#      lib/bayan-pdf.cyr does, so "the fold is the package" is false for a dep's bayan-pdf module: the
#      STDLIB's lib/bayan-pdf.cyr is brought in and included in its place, one copy, and the note says
#      so. The fixture's dep copy answers -7 where the stdlib's answers a handle. Shapes: the leaf
#      `bayan`, `bayan` + `bayan-pdf`, and `bayan-pdf` alone, each with the dep's dist/bayan-pdf.cyr,
#      src/pdf.cyr, modular `pdf` and src/pdf_flow.cyr (a PIECE of the profile: the stem bayan_pdf_flow
#      resolves to bayan-pdf); a dist/bayan-pdf-flow.cyr, the piece spelled with '-'; a stale dep copy is
#      replaced; `--verify` stays green.
#   6. (6.7.22) `bayan-pdf` in [deps] stdlib: deps, the lock and `lib sync` carry the file, and a program
#      that calls bayan_pdf_new with `bayan` alone is refused with the hint naming 'bayan-pdf'.
# MUTATION (6.7.22, measured; CYRIUS_BIN names the CLI graded): a CLI built before the fix -> 14 RED in axis 5,
# all twelve shapes, the '-' row and the relock row (the function undefined with `bayan` alone;
# lib/bayan-pdf.cyr deleted with both declared; two copies, the dep's running, with `bayan-pdf` alone and
# src/ or modular); the profile never looked up in the snapshot (`_dep_snapshot_profile` returning 0) -> the
# same fourteen; its loop trying the whole stem only (`e = e - 1;` made `e = 0;`) -> 4 RED, the three
# src/pdf_flow.cyr shapes and the '-' row; '-' no longer ending a piece (`c == 45` dropped) -> the '-' row RED.
# Exit 77 when it could not run (no compiler, no CLI, no stdlib to stage).
# PREMISE (6.7.21, test-suite pass B): axis 2's program exits 42 on the fold's sha256_bsig0 (it
# exited 0) and must be a non-empty ELF: a compiler that accepted everything and emitted NOTHING
# passed (the CLI wrote an empty app, which ran as an empty shell script and exited 0). MUTATION
# (measured): scripts/stub-sweep.sh's stub A (accepts all, emits nothing) and stub B (refuses all)
# -> RED; build/cycc -> green. CHANGELOG [6.7.21]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
CY=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
VER=$(cat "$ROOT/VERSION")
[ -x "$CC" ] || { echo "SKIP: deps_stdlib_profile_not_vendored: no compiler at $CC"; exit 77; }
[ -x "$CY" ] || { echo "SKIP: deps_stdlib_profile_not_vendored: no CLI at $CY"; exit 77; }
[ -f "$ROOT/lib/sigil.cyr" ] || { echo "SKIP: deps_stdlib_profile_not_vendored: no lib/sigil.cyr in the tree"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: deps_stdlib_profile_not_vendored: mktemp -d failed"; exit 1; }
trap 'rm -rf "$W"' EXIT
fails=0
ok()  { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; fails=$((fails + 1)); }

# A hermetic home: the tree's lib/ as the pinned snapshot, and the CLI beside its compiler.
mkdir -p "$W/home/versions/$VER" "$W/home/bin"
cp -R "$ROOT/lib" "$W/home/versions/$VER/lib" && cp "$CY" "$W/home/bin/cyrius" && cp "$CC" "$W/home/bin/cycc" \
    && chmod +x "$W/home/bin/cyrius" "$W/home/bin/cycc" \
    || { echo "SKIP: deps_stdlib_profile_not_vendored: could not stage the hermetic home"; exit 77; }
CLI="$W/home/bin/cyrius"

mkdir -p "$W/thinsig/dist" "$W/thinsig/src" "$W/librox/dist" "$W/consumer/src"
printf '[package]\nname = "sigil"\nversion = "3.12.18"\n' > "$W/thinsig/cyrius.cyml"
printf '# thin profile (an older sigil)\nfn sha256_bsig0(a, b, c): i64 { return 0; }\n' > "$W/thinsig/dist/sigil-mldsa.cyr"
printf 'fn thin_hexz(x): i64 { return x; }\n' > "$W/thinsig/src/hexz.cyr"
cat > "$W/librox/cyrius.cyml" <<EOF
[package]
name = "librox"
version = "1.0.0"

[deps.sigil]
path = "../thinsig"
modules = ["dist/sigil-mldsa.cyr", "src/hexz.cyr"]
EOF
printf 'fn librox_do(): i64 { return sha256_bsig0(1); }\n' > "$W/librox/dist/librox.cyr"
# bote's own stdlib list up to sigil — what the sigil fold needs in scope.
LEAVES='"string", "fmt", "alloc", "vec", "str", "slice", "syscalls", "io", "args", "assert", "hashmap", "bayan", "fnptr", "chrono", "tagged", "freelist", "thread", "atomic", "sync", "thread_local", "sakshi", "ct", "keccak", "random"'
mkcons() {  # mkcons <with-sigil-leaf: yes|no>
    if [ "$1" = yes ]; then ST="$LEAVES, \"sigil\""; else ST="$LEAVES"; fi
    cat > "$W/consumer/cyrius.cyml" <<EOF
[package]
name = "consumer"
version = "0.1.0"
cyrius = "$VER"

[deps]
stdlib = [$ST]

[deps.librox]
path = "../librox"
modules = ["dist/librox.cyr"]
EOF
}
printf 'fn main(): i64 {\n    var r = librox_do();\n    if (r == 0) { return 1; }\n    return 42;\n}\nsyscall(60, main());\n' > "$W/consumer/src/main.cyr"
run() { ( cd "$W/consumer" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 "$CLI" "$@" 2>&1 ); }

# ── axis 1: the resolve keeps the fold and vendors no profile file ─────────────────────
mkcons yes
O1=$(run deps); R1=$?
[ "$R1" = 0 ] && ok "cyrius deps succeeds (rc 0)" || bad "cyrius deps failed (rc $R1): $(echo "$O1" | tail -3)"
[ -f "$W/consumer/lib/sigil-mldsa.cyr" ] && bad "lib/sigil-mldsa.cyr was vendored beside the stdlib fold" || ok "lib/sigil-mldsa.cyr not vendored"
[ -f "$W/consumer/lib/sigil_hexz.cyr" ] && bad "lib/sigil_hexz.cyr was vendored beside the stdlib fold" || ok "lib/sigil_hexz.cyr not vendored"
cmp -s "$W/consumer/lib/sigil.cyr" "$ROOT/lib/sigil.cyr" && ok "lib/sigil.cyr is the snapshot's fold" \
    || bad "lib/sigil.cyr is not the snapshot's fold"
echo "$O1" | grep -q "\[deps.sigil\] dist/sigil-mldsa.cyr not vendored" && ok "the kept fold is named" \
    || bad "no note names the skipped profile module: $(echo "$O1" | tail -3)"

# ── axis 2: the build succeeds on the fold alone ───────────────────────────────────────
O2=$(run build src/main.cyr "$W/consumer/app"); R2=$?
[ "$R2" = 0 ] && ok "cyrius build succeeds (rc 0)" || bad "cyrius build failed (rc $R2): $(echo "$O2" | grep -iE 'error|duplicate' | head -3)"
echo "$O2" | grep -q 'duplicate fn' && bad "the build still carries duplicate fns: $(echo "$O2" | grep 'duplicate fn' | head -2)" || ok "no duplicate fn"
echo "$O2" | grep -qiE 'not found|cannot open|missing include' && bad "a missing include: $(echo "$O2" | grep -iE 'not found|cannot open|missing include' | head -2)" || ok "no missing include"
if [ "$R2" = 0 ]; then
    if [ "$(head -c 4 "$W/consumer/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" != 7f454c46 ]; then
        bad "premise: the build exited 0 but app is not an ELF ($(wc -c < "$W/consumer/app" 2>/dev/null || echo 0) bytes)"
    else
        RA=0; "$W/consumer/app" || RA=$?
        [ "$RA" = 42 ] && ok "the program runs on the fold's sha256_bsig0 (exit 42)" || bad "the program exited $RA, want 42 (1 = it ran the thin profile's sha256_bsig0)"
    fi
fi

# ── axis 3: a stale profile copy from an earlier resolution is removed ─────────────────
cp "$W/thinsig/dist/sigil-mldsa.cyr" "$W/consumer/lib/sigil-mldsa.cyr"
O3=$(run deps); R3=$?
[ "$R3" = 0 ] && [ ! -f "$W/consumer/lib/sigil-mldsa.cyr" ] && ok "a stale lib/sigil-mldsa.cyr is removed" \
    || bad "a stale lib/sigil-mldsa.cyr survived the resolve (rc $R3)"
grep -q 'sigil-mldsa' "$W/consumer/cyrius.lock" 2>/dev/null && bad "cyrius.lock still lists sigil-mldsa" || ok "cyrius.lock does not list it"

# ── axis 4: ANTI-VACUOUS — no stdlib `sigil`, and the thin profile IS the package ──────
rm -rf "$W/consumer/lib" "$W/consumer/cyrius.lock"
mkcons no
O4=$(run deps); R4=$?
[ "$R4" = 0 ] && [ -f "$W/consumer/lib/sigil-mldsa.cyr" ] && [ -f "$W/consumer/lib/sigil_hexz.cyr" ] \
    && ok "without the stdlib leaf the thin profile is vendored (the fixture exercises the path)" \
    || bad "without the stdlib leaf the thin profile was not vendored (rc $R4): $(echo "$O4" | tail -3)"

# ── axis 5: the package's second file — the stdlib's lib/bayan-pdf.cyr stands in for a dep's ────────
mkdir -p "$W/bayan/dist/bayan" "$W/bayan/src" "$W/libx/dist"
printf '[package]\nname = "bayan"\nversion = "1.11.2"\n' > "$W/bayan/cyrius.cyml"
printf '# a dep copy of the PDF profile\nfn bayan_pdf_new(): i64 { return 0 - 7; }\n' > "$W/bayan/dist/bayan-pdf.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/src/pdf.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/dist/bayan/pdf.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/src/pdf_flow.cyr"
cp "$W/bayan/dist/bayan-pdf.cyr" "$W/bayan/dist/bayan-pdf-flow.cyr"
printf 'pdf = []\n' > "$W/bayan/dist/bayan/index.cyml"
printf 'fn libx_do(): i64 { return bayan_pdf_new(); }\n' > "$W/libx/dist/libx.cyr"
C5="$W/cons5"
run5() { ( cd "$C5" && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 300 "$CLI" "$@" 2>&1 ); }
cons5() {  # cons5 <extra stdlib leaves> <with the dep: yes|no>
    rm -rf "$C5"; mkdir -p "$C5/src"
    printf '[package]\nname = "cons5"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["syscalls", "alloc", "string", %s]\n' \
        "$VER" "$1" > "$C5/cyrius.cyml"
    call=bayan_pdf_new
    if [ "$2" = yes ]; then
        printf '\n[deps.libx]\npath = "../libx"\nmodules = ["dist/libx.cyr"]\n' >> "$C5/cyrius.cyml"
        call=libx_do
    fi
    printf 'fn main(): i64 {\n    alloc_init();\n    var d = %s();\n    if (d == 0 - 7) { return 7; }\n    if (d == 0) { return 1; }\n    return 42;\n}\nsyscall(60, main());\n' \
        "$call" > "$C5/src/main.cyr"
}
# shape5 <label> <stdlib leaves> <the dep's selection line>: resolve, build, run; one verdict
shape5() {
    printf '[package]\nname = "libx"\nversion = "1.0.0"\n\n[deps.bayan]\npath = "../bayan"\n%s\n' "$3" > "$W/libx/cyrius.cyml"
    cons5 "$2" yes
    why=""
    OD=$(run5 deps) || why="$why deps failed;"
    cmp -s "$C5/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" || why="$why lib/bayan-pdf.cyr is not the stdlib's;"
    for c in bayan_pdf bayan_pdf_flow bayan-pdf-flow; do
        [ ! -e "$C5/lib/$c.cyr" ] || why="$why the dep's copy was vendored as lib/$c.cyr;"
    done
    [ "$(grep -cE 'lib/bayan[-_]pdf([-_]flow)?\.cyr' "$C5/cyrius.lock" 2>/dev/null)" = 1 ] || why="$why cyrius.lock does not hold one PDF line;"
    echo "$OD" | grep -q 'not vendored — the stdlib ships it as lib/bayan-pdf.cyr' || why="$why no note names the stdlib's file;"
    OB=$(run5 build src/main.cyr "$C5/app") || why="$why build: $(echo "$OB" | grep -m1 -E 'undefined|^error');"
    ! echo "$OB" | grep -qE 'duplicate fn|cannot open|toolchain.s copy' || why="$why $(echo "$OB" | grep -m1 -E 'duplicate fn|cannot open|toolchain.s copy');"
    RA=none
    if [ "$(head -c 4 "$C5/app" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ]; then RA=0; "$C5/app" || RA=$?; fi
    [ "$RA" = 42 ] || why="$why the program exited $RA, want 42 (7 = the dep's copy ran);"
    run5 deps --verify > /dev/null || why="$why deps --verify failed;"
    if [ -z "$why" ]; then ok "bayan-pdf, $1: the stdlib's one copy, noted, locked, and it runs"; else bad "bayan-pdf, $1:$why"; fi
}
for leaves in '"bayan"' '"bayan", "bayan-pdf"' '"bayan-pdf"'; do
    l=$(echo "$leaves" | tr -d '"')
    shape5 "leaves $l + a dep's dist/bayan-pdf.cyr" "$leaves" 'modules = ["dist/bayan-pdf.cyr"]'
    shape5 "leaves $l + a dep's src/pdf.cyr" "$leaves" 'modules = ["src/pdf.cyr"]'
    shape5 "leaves $l + a dep's modular pdf" "$leaves" 'modular = ["pdf"]'
    shape5 "leaves $l + a dep's src/pdf_flow.cyr" "$leaves" 'modules = ["src/pdf_flow.cyr"]'
done
shape5 "leaves bayan + a dep's dist/bayan-pdf-flow.cyr" '"bayan"' 'modules = ["dist/bayan-pdf-flow.cyr"]'
# no bayan leaf at all: the dep's copy IS the package's (anti-vacuous); then the leaf is added over it
printf '[package]\nname = "libx"\nversion = "1.0.0"\n\n[deps.bayan]\npath = "../bayan"\nmodules = ["dist/bayan-pdf.cyr"]\n' > "$W/libx/cyrius.cyml"
cons5 '"vec"' yes
run5 deps > /dev/null
cmp -s "$C5/lib/bayan-pdf.cyr" "$W/bayan/dist/bayan-pdf.cyr" && ok "with no bayan leaf the dep's bayan-pdf is vendored (the fixture exercises the path)" \
    || bad "with no bayan leaf the dep's bayan-pdf was not vendored"
sed -i 's/"vec"\]/"bayan"]/' "$C5/cyrius.cyml"
run5 deps --relock > /dev/null
cmp -s "$C5/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" && ok "the leaf bayan added (--relock): the stale dep copy is the stdlib's file now" \
    || bad "the leaf bayan added (--relock): lib/bayan-pdf.cyr is still the dep's copy"

# ── axis 6: the leaf `bayan-pdf` itself, and the hint for a program that lacks it ───────────────────
cons5 '"bayan", "bayan-pdf"' no
why=""
run5 deps > /dev/null || why="$why deps failed;"
grep -q '  lib/bayan-pdf\.cyr$' "$C5/cyrius.lock" 2>/dev/null || why="$why not in cyrius.lock;"
run5 build src/main.cyr "$C5/app" > /dev/null || why="$why build failed;"
RA=0; "$C5/app" || RA=$?; [ "$RA" = 42 ] || why="$why the program exited $RA, want 42;"
rm -rf "$C5/lib"; run5 lib sync > /dev/null; cmp -s "$C5/lib/bayan-pdf.cyr" "$ROOT/lib/bayan-pdf.cyr" || why="$why lib sync did not bring it;"
[ -z "$why" ] && ok "[deps] stdlib \"bayan-pdf\": deps, the lock, build and lib sync carry lib/bayan-pdf.cyr" || bad "[deps] stdlib \"bayan-pdf\":$why"
cons5 '"bayan"' no
OH=$(run5 build src/main.cyr "$C5/app") && bad "a program that calls bayan_pdf_new with the leaf bayan alone built" \
    || { echo "$OH" | grep -q "hint: 'bayan_pdf_new' is defined by stdlib leaf 'bayan-pdf'" && ok "bayan_pdf_new with the leaf bayan alone: refused, and the hint names 'bayan-pdf'" \
        || bad "bayan_pdf_new with the leaf bayan alone: no hint names 'bayan-pdf': $(echo "$OH" | tail -2)"; }

echo ""
if [ "$fails" = "0" ]; then
    echo "PASS: deps_stdlib_profile_not_vendored — a thin profile of a stdlib leaf is neither vendored nor included and the fold builds alone; bayan's second file, lib/bayan-pdf.cyr, is the stdlib's own copy in every shape"
    exit 0
fi
echo "FAIL: deps_stdlib_profile_not_vendored — $fails assertion(s) failed"
exit 1
