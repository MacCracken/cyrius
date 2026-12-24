#!/bin/sh
# deps_feature_names_own_dep.sh — a `[features]` entry that lists its OWN name turns on the
# optional dependency of that name; a `[groups]` entry that lists its own name vendors the stdlib
# leaf of that name when one exists.
#
# 6.7.20 (issues/archived/2026-12-03-feature-naming-its-own-optional-dep-never-activates-it.md, filed from a
# port's manifest). `ranga = ["ranga", "mabda"]` beside an optional [deps.ranga] is the natural way
# to write "this feature turns on the dependency of the same name, plus these others". MEASURED on
# 6.7.19 (row F1): `cyrius -v deps --features ranga` vendored mabda, printed
# `skip optional dep (no active feature): ranga` and never vendored ranga, rc 0. The expansion
# marked the feature seen and then met its own name as a member, still a feature name, and skipped
# it as a cycle, so the dep name never reached the active set. One walk (`_dep_table_expand`,
# cbt/deps/leaves.cyr) serves [features] and [groups]; for [features] a member equal to its
# entry's own name is the dep of that name; every other cycle is still skipped.
# [groups] (6.7.20's D15, the user 2026-12-13): a group's own name among its members is the stdlib
# leaf of that name WHEN ONE EXISTS (`fmt = ["fmt", "string"]` vendors fmt: G3-G5 — on 6.7.19 fmt
# was skipped as a cycle and never vendored); with no such leaf (`std = ["std", "fmt"]`) it stays a
# skipped cycle, the resolve byte-identical to 6.7.19's (G1) — nothing that resolves is refused.
#
# Anti-vacuous rows: a feature that does NOT list ranga leaves it off (F2); the implicit feature
# (an optional dep named by --features with no [features] entry) still turns it on (F3); a
# two-feature cycle and a group cycle terminate (F4, G2); `default` and --no-default-features
# (F5); the dry run reads the same set (F6); a self-member no leaf has changes nothing (G1).
#
# Hermetic: a mktemp CYRIUS_HOME with the CLI built FROM SOURCE as the pin's own wrapper, local
# file:// origins, no system / global gitconfig. Expected bytes come from the origins
# (`git show 1.0.0:…`) and the in-tree lib/, never from the resolver under test.
# CYRIUS_GATE_CLI=<built cyrius> runs it where build/cycc is foreign; else a non-Linux host SKIPs.
#
# Mutation ledger (MEASURED, each mutant built from cbt/ and run via CYRIUS_GATE_CLI):
#   the 6.7.19 CLI (cbt/ before the [features] fix)              -> F1 F4 F5 F6 red
#   the 6.7.20 wave-1 CLI (groups: every self-member a cycle)    -> G3 G3b G4 G5 red
#   the [features] rule applied to [groups] (no leaf probe)      -> G1 G4 red (rc 1: lib/std.cyr)
#   `requires` expanded with no stdlib dir (named.cyr)           -> G4 red (fmt_int undefined)
#   the leaf probe without the directory family                  -> G5 red (lib/unicode/ empty)
#   the walk without its `seen` guard                            -> F4 G1 G2 G4 red (rc 139: it never ends)
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
OS=$(uname -s 2>/dev/null || echo unknown)
G=deps_feature_names_own_dep
command -v git >/dev/null 2>&1 || { echo "SKIP: $G: git not found"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'chmod -R u+w "$W" 2>/dev/null || true; rm -rf "$W"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
V=$(tr -d '[:space:]' < "$ROOT/VERSION")

nohost() {
    if [ "$OS" = Linux ]; then echo "FAIL: $G: $1"; exit 1; fi
    echo "SKIP: $G: $1 (pass CYRIUS_GATE_CLI=<built cyrius> to run here)"; exit 77
}
if [ -n "${CYRIUS_GATE_CLI:-}" ]; then
    [ -x "$CYRIUS_GATE_CLI" ] || { echo "FAIL: $G: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is not executable"; exit 1; }
    # an EMPTY file "executes" (as an empty shell script, exit 0): named, not read as a CLI doing nothing
    [ -s "$CYRIUS_GATE_CLI" ] || { echo "FAIL: $G: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is EMPTY"; exit 1; }
    cp "$CYRIUS_GATE_CLI" "$W/cyrius"
else
    [ -x "$CC" ] || nohost "build/cycc missing"
    ( cd "$ROOT" && cat cbt/cyrius.cyr | "$CC" > "$W/cyrius" 2>/dev/null ) || nohost "could not build cbt/cyrius.cyr"
    [ -s "$W/cyrius" ] || nohost "cbt/cyrius.cyr built an EMPTY binary"
fi
chmod +x "$W/cyrius"
"$W/cyrius" --version >/dev/null 2>&1 || nohost "the CLI under test does not execute here"
H="$W/home"; mkdir -p "$H/versions/$V/bin" "$H/versions/$V/lib" "$H/deps"
cp -r "$ROOT/lib/." "$H/versions/$V/lib/"
cp "$W/cyrius" "$H/versions/$V/bin/cyrius"; chmod +x "$H/versions/$V/bin/cyrius"
# G3b builds with the tree's compiler when it executes here; where it does not, G3b is named as
# not run (and the floor drops by one), never passed silently.
CCRUN=""
if [ -x "$CC" ] && "$CC" --version >/dev/null 2>&1; then
    cp "$CC" "$H/versions/$V/bin/cycc"; chmod +x "$H/versions/$V/bin/cycc"; CCRUN=1
else echo "  SKIP: G3b — $CC does not execute here"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
printf '%s\n' "$V" > "$H/current"; ln -s "$H/versions/$V/bin" "$H/bin"; ln -s "$H/versions/$V/lib" "$H/lib"
CY="$H/versions/$V/bin/cyrius"
export CYRIUS_HOME="$H"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/gitconfig" GIT_ALLOW_PROTOCOL=file
printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n[advice]\n\tdetachedHead = false\n' > "$W/gitconfig"

# ── the origins: ranga and mabda, each one module at tag 1.0.0 ──────────────────────────────
for d in ranga mabda; do
    O="$W/o/$d"; mkdir -p "$O/dist"
    ( cd "$O" && git init -q . && printf 'fn %s_v(): i64 { return 1; }\n' "$d" > "dist/$d.cyr" \
      && git add -A && git commit -qm v1 && git tag 1.0.0 )
    git -C "$O" show "1.0.0:dist/$d.cyr" > "$W/$d.want"
    [ -s "$W/$d.want" ] || { echo "FAIL: $G: origin $d not built"; exit 1; }
done

mkp() {   # $1 = project dir; stdin = the [features] / [groups] / [deps] lines; both optional deps follow
    mkdir -p "$1/src"
    { printf '[package]\nname = "p"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n' "$V"; cat
      printf '\n[deps.ranga]\ngit = "file://%s"\ntag = "1.0.0"\nmodules = ["dist/ranga.cyr"]\noptional = true\n' "$W/o/ranga"
      printf '\n[deps.mabda]\ngit = "file://%s"\ntag = "1.0.0"\nmodules = ["dist/mabda.cyr"]\noptional = true\n' "$W/o/mabda"
    } > "$1/cyrius.cyml"
    printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$1/src/main.cyr"
}
run() {   # $1 = project dir, $2.. = verb; sets rc, writes $1.out / $1.err
    d=$1; shift
    rc=0; if ( cd "$d" && "$CY" "$@" > "$d.out" 2> "$d.err" ); then rc=0; else rc=$?; fi
}
# run under a deadline where `timeout` exists: a walk that never ends is the failure, not a hung gate
TO=""; command -v timeout >/dev/null 2>&1 && TO="timeout 20"
run_t() {
    d=$1; shift
    rc=0; if ( cd "$d" && $TO "$CY" "$@" > "$d.out" 2> "$d.err" ); then rc=0; else rc=$?; fi
}
has() { cmp -s "$1/lib/$2.cyr" "$W/$2.want"; }       # $1 = project, $2 = dep: vendored, origin bytes
lacks() { [ ! -e "$1/lib/$2.cyr" ]; }
skipped() { grep -qxF "  skip optional dep (no active feature): $2" "$1.err"; }   # -v's line
libls() { ls "$1/lib" 2>/dev/null | tr '\n' ' '; }

# ── F1: the filed shape — the feature `ranga` lists ranga itself ────────────────────────────
P="$W/f1"; mkp "$P" <<'EOF'
[features]
gpu = ["mabda"]
ranga = ["ranga", "mabda"]
EOF
run "$P" -v deps --features ranga
if [ "$rc" -eq 0 ] && has "$P" ranga && has "$P" mabda && ! grep -qF 'skip optional dep' "$P.err"; then
    ok "F1 ranga = [\"ranga\", \"mabda\"], --features ranga: lib/ranga.cyr and lib/mabda.cyr vendored, no 'skip optional dep' line"
else bad "F1 (rc=$rc lib=[$(libls "$P")]): $(grep -F 'skip optional' "$P.err" | head -2)"; fi

# ── F2 (anti-vacuous): a feature that does not list ranga leaves it off ──────────────────────
P="$W/f2"; mkp "$P" <<'EOF'
[features]
gpu = ["mabda"]
ranga = ["ranga", "mabda"]
EOF
run "$P" -v deps --features gpu
if [ "$rc" -eq 0 ] && has "$P" mabda && lacks "$P" ranga && skipped "$P" ranga; then
    ok "F2 --features gpu (gpu = [\"mabda\"]): mabda vendored, ranga skipped by name and absent"
else bad "F2 (rc=$rc lib=[$(libls "$P")]): $(head -3 "$P.err")"; fi

# ── F3 (anti-vacuous): the implicit feature — no [features] entry named ranga ────────────────
P="$W/f3"; mkp "$P" <<'EOF'
[features]
gpu = ["mabda"]
EOF
run "$P" -v deps --features ranga
if [ "$rc" -eq 0 ] && has "$P" ranga && lacks "$P" mabda && skipped "$P" mabda; then
    ok "F3 the implicit feature: --features ranga with no [features] entry vendors ranga alone"
else bad "F3 (rc=$rc lib=[$(libls "$P")]): $(head -3 "$P.err")"; fi

# ── F4: cycles still terminate — a two-feature cycle, and one carrying self-names ─────────────
P="$W/f4a"; mkp "$P" <<'EOF'
[features]
a = ["b"]
b = ["a"]
EOF
run_t "$P" -v deps --features a; rca=$rc
P="$W/f4b"; mkp "$P" <<'EOF'
[features]
ranga = ["mabda", "ranga", "mabda"]
mabda = ["ranga", "mabda"]
EOF
run_t "$P" -v deps --features ranga; rcb=$rc
if [ "$rca" -eq 0 ] && lacks "$W/f4a" ranga && lacks "$W/f4a" mabda \
   && [ "$rcb" -eq 0 ] && has "$W/f4b" ranga && has "$W/f4b" mabda; then
    ok "F4 a = [\"b\"], b = [\"a\"] terminates (nothing on); ranga <-> mabda, each listing itself, turns both on"
else bad "F4 (rca=$rca rcb=$rcb liba=[$(libls "$W/f4a")] libb=[$(libls "$W/f4b")])"; fi

# ── F5: the default set reads the same walk; --no-default-features turns it off ─────────────
P="$W/f5a"; mkp "$P" <<'EOF'
[features]
default = ["ranga"]
ranga = ["ranga"]
EOF
run "$P" -v deps; rca=$rc
P="$W/f5b"; mkp "$P" <<'EOF'
[features]
default = ["ranga"]
ranga = ["ranga"]
EOF
run "$P" -v deps --no-default-features; rcb=$rc
if [ "$rca" -eq 0 ] && has "$W/f5a" ranga && lacks "$W/f5a" mabda \
   && [ "$rcb" -eq 0 ] && lacks "$W/f5b" ranga && skipped "$W/f5b" ranga; then
    ok "F5 default = [\"ranga\"], ranga = [\"ranga\"]: a plain deps vendors ranga; --no-default-features does not"
else bad "F5 (rca=$rca rcb=$rcb liba=[$(libls "$W/f5a")] libb=[$(libls "$W/f5b")])"; fi

# ── F6: the dry run lists what the real run resolves ─────────────────────────────────────────
P="$W/f6"; mkp "$P" <<'EOF'
[features]
ranga = ["ranga", "mabda"]
EOF
run "$P" deps --dry-run --features ranga
if [ "$rc" -eq 0 ] && grep -q '^  ranga  tag 1\.0\.0 from file://' "$P.out" && grep -q '^  mabda  tag 1\.0\.0 from file://' "$P.out" \
   && ! grep -qF 'skipped: optional' "$P.out"; then
    ok "F6 deps --dry-run --features ranga lists ranga and mabda, neither skipped"
else bad "F6 (rc=$rc): $(tr '\n' '|' < "$P.out")"; fi

# ── G1 / G2: [groups] runs the same walk; a self-member no leaf has is still a cycle ──────────
# G1: no leaf is named std, so `std` among std's members is a skipped cycle and the resolve is
# 6.7.19's, byte for byte: lib/, cyrius.lock and the -v report equal those of the control manifest
# that never lists std (G1c, `std = ["fmt"]`) — the self-member contributes nothing.
P="$W/g1"; mkp "$P" <<'EOF'
[groups]
std = ["std", "fmt"]

[deps]
stdlib = ["std"]
EOF
run "$P" -v deps; rc1=$rc
P="$W/g1c"; mkp "$P" <<'EOF'
[groups]
std = ["fmt"]

[deps]
stdlib = ["std"]
EOF
run "$P" -v deps; rcc=$rc
if [ "$rc1" -eq 0 ] && [ "$rcc" -eq 0 ] && cmp -s "$W/g1/lib/fmt.cyr" "$ROOT/lib/fmt.cyr" && lacks "$W/g1" std \
   && diff -r "$W/g1/lib" "$W/g1c/lib" >/dev/null && cmp -s "$W/g1/cyrius.lock" "$W/g1c/cyrius.lock" \
   && cmp -s "$W/g1.err" "$W/g1c.err"; then
    ok "G1 [groups] std = [\"std\", \"fmt\"], stdlib = [\"std\"]: no leaf named std, so a cycle — lib/, cyrius.lock and -v equal std = [\"fmt\"]'s (6.7.19's result)"
else bad "G1 (rc=$rc1 rcc=$rcc lib=[$(libls "$W/g1")]): $(head -2 "$W/g1.err")"; fi
P="$W/g2"; mkp "$P" <<'EOF'
[groups]
g1 = ["g2", "string"]
g2 = ["g1", "fmt"]

[deps]
stdlib = ["g1"]
EOF
run_t "$P" deps
if [ "$rc" -eq 0 ] && [ -f "$P/lib/string.cyr" ] && [ -f "$P/lib/fmt.cyr" ] && lacks "$P" g1 && lacks "$P" g2; then
    ok "G2 g1 = [\"g2\", \"string\"], g2 = [\"g1\", \"fmt\"]: terminates, vendors string and fmt, no leaf named g1 / g2"
else bad "G2 (rc=$rc lib=[$(libls "$P")]): $(head -2 "$P.err")"; fi

# ── G3-G5: a [groups] entry naming itself is the stdlib leaf of that name when one exists ─────
# (6.7.20's D15, the user 2026-12-13.) MEASURED on 6.7.19 (G3): `fmt = ["fmt", "string"]`,
# `stdlib = ["fmt"]` vendored string only and printed `stdlib: string`, rc 0 — fmt was skipped as
# a cycle, so a build calling fmt_int found it undefined.
leafgot() { cmp -s "$1/lib/$2.cyr" "$ROOT/lib/$2.cyr" && grep -qxF "  stdlib: $2" "$1.err"; }   # vendored + its include pushed
P="$W/g3"; mkp "$P" <<'EOF'
[groups]
fmt = ["fmt", "string"]

[deps]
stdlib = ["fmt"]
EOF
run "$P" -v deps
if [ "$rc" -eq 0 ] && leafgot "$P" fmt && leafgot "$P" string; then
    ok "G3 [groups] fmt = [\"fmt\", \"string\"], stdlib = [\"fmt\"]: lib/fmt.cyr and lib/string.cyr vendored, both pushed (-v lists both)"
else bad "G3 (rc=$rc lib=[$(libls "$P")]): $(tr '\n' '|' < "$P.err" | cut -c1-300)"; fi
# G3b: the build that the vendored fmt serves — fmt_int resolves (it was undefined on 6.7.19)
if [ -n "$CCRUN" ]; then
    printf 'fn main(): i64 { fmt_int(42); return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$P/src/main.cyr"
    rc=0; if ( cd "$P" && "$CY" build src/main.cyr ./out > "$P.bout" 2>&1 ); then rc=0; else rc=$?; fi
    o=""; [ "$rc" -eq 0 ] && [ -x "$P/out" ] && o=$("$P/out" 2>/dev/null || true)
    if [ "$rc" -eq 0 ] && [ "$o" = 42 ]; then
        ok "G3b cyrius build of a main calling fmt_int under that manifest: rc 0, prints 42"
    else bad "G3b (rc=$rc out='$o'): $(head -3 "$P.bout")"; fi
fi
# G4: the same rule where a [deps.NAME] requires names the group; the no-leaf shape unchanged
P="$W/g4"; mkdir -p "$P/src"; printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$P/src/main.cyr"
printf '[package]\nname = "p"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[groups]\nfmt = ["fmt", "string"]\nstd = ["std", "vec"]\n\n[deps.ranga]\ngit = "file://%s"\ntag = "1.0.0"\nmodules = ["dist/ranga.cyr"]\nrequires = ["fmt", "std"]\n' "$V" "$W/o/ranga" > "$P/cyrius.cyml"
run "$P" -v deps; rc4=$rc
lg() { cmp -s "$P/lib/$1.cyr" "$ROOT/lib/$1.cyr"; }
bok=1; bnote="build not run"   # where the compiler runs, a main calling fmt_int builds against that resolve
if [ -n "$CCRUN" ] && [ "$rc4" -eq 0 ]; then
    printf 'fn main(): i64 { fmt_int(42); return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$P/src/main.cyr"
    o=""; if ( cd "$P" && "$CY" build src/main.cyr ./out > "$P.bout" 2>&1 ); then rcb=0; else rcb=$?; fi
    [ "$rcb" -eq 0 ] && [ -x "$P/out" ] && o=$("$P/out" 2>/dev/null || true)
    bok=0; [ "$rcb" -eq 0 ] && [ "$o" = 42 ] && bok=1
    bnote="build rc=$rcb out='$o' $(grep -m1 undefined "$P.bout" 2>/dev/null || true)"
fi
if [ "$rc4" -eq 0 ] && has "$P" ranga && lg fmt && lg string && lg vec && lacks "$P" std && [ "$bok" -eq 1 ]; then
    ok "G4 requires = [\"fmt\", \"std\"] with fmt = [\"fmt\", \"string\"], std = [\"std\", \"vec\"]: fmt, string and vec pulled, no lib/std.cyr, rc 0${CCRUN:+; a build calling fmt_int prints 42}"
else bad "G4 (rc=$rc4, $bnote, lib=[$(libls "$P")]): $(tr '\n' '|' < "$P.err" | cut -c1-200)"; fi
# G5: a directory-family leaf counts — `unicode` is lib/unicode/*.cyr, no lib/unicode.cyr
P="$W/g5"; mkp "$P" <<'EOF'
[groups]
unicode = ["unicode", "string"]

[deps]
stdlib = ["unicode"]
EOF
run "$P" -v deps
nu=$(ls "$ROOT/lib/unicode" 2>/dev/null | grep -c '\.cyr$' || true); gu=$(ls "$P/lib/unicode" 2>/dev/null | grep -c '\.cyr$' || true)
if [ "$rc" -eq 0 ] && [ "$nu" -gt 0 ] && [ "$gu" -eq "$nu" ] && diff -r "$P/lib/unicode" "$ROOT/lib/unicode" >/dev/null \
   && leafgot "$P" string; then
    ok "G5 unicode = [\"unicode\", \"string\"]: the lib/unicode/ family ($nu files) and string vendored"
else bad "G5 (rc=$rc unicode files=$gu/$nu lib=[$(libls "$P")]): $(head -2 "$P.err")"; fi

echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
FLOOR=11; [ -n "$CCRUN" ] && FLOOR=12
[ "$pass" -ge "$FLOOR" ] || { echo "FAIL: $G: only $pass axes ran (floor $FLOOR)"; exit 1; }
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — an entry listing its own name: [features] turns on that dep, [groups] vendors that leaf when one exists; other cycles still end"
