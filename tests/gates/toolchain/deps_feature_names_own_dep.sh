#!/bin/sh
# deps_feature_names_own_dep.sh — a `[features]` entry that lists its OWN name turns on the
# optional dependency of that name.
#
# 6.7.20 (issues/2026-12-03-feature-naming-its-own-optional-dep-never-activates-it.md, filed from a
# port's manifest). `ranga = ["ranga", "mabda"]` beside an optional [deps.ranga] is the natural way
# to write "this feature turns on the dependency of the same name, plus these others". MEASURED on
# 6.7.19 (row F1): `cyrius -v deps --features ranga` vendored mabda, printed
# `skip optional dep (no active feature): ranga` and never vendored ranga, rc 0. The expansion
# marked the feature seen and then met its own name as a member, still a feature name, and skipped
# it as a cycle, so the dep name never reached the active set. One walk (`_dep_table_expand`,
# cbt/deps/leaves.cyr) serves [features] and [groups]; for [features] a member equal to its
# entry's own name is the dep of that name; every other cycle is still skipped. [groups] keeps
# the cycle reading (G1): a group listing its own name that no leaf has (`std = ["std", "fmt"]`)
# resolves today, and reading the self-member as a leaf would refuse it — the user's call.
#
# Anti-vacuous rows: a feature that does NOT list ranga leaves it off (F2); the implicit feature
# (an optional dep named by --features with no [features] entry) still turns it on (F3); a
# two-feature cycle and a group cycle terminate (F4, G2); `default` and --no-default-features
# (F5); the dry run reads the same set (F6); [groups] unchanged (G1).
#
# Hermetic: a mktemp CYRIUS_HOME with the CLI built FROM SOURCE as the pin's own wrapper, local
# file:// origins, no system / global gitconfig. Expected bytes come from the origins
# (`git show 1.0.0:…`) and the in-tree lib/, never from the resolver under test.
# CYRIUS_GATE_CLI=<built cyrius> runs it where build/cycc is foreign; else a non-Linux host SKIPs.
#
# Mutation ledger (MEASURED, each mutant built from cbt/ and run via CYRIUS_GATE_CLI):
#   the 6.7.19 CLI (cbt/ before the fix)                         -> F1 F4 F5 F6 red
#   the self-name rule applied to [groups] too                   -> G1 red (rc 1: lib/std.cyr)
#   the walk without its `seen` guard                            -> F4 G2 red (rc 139: it never ends)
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

# ── G1 / G2: [groups] runs the same walk with the cycle reading kept ────────────────────────
# (no leaf is named std: reading the self-member as a leaf would refuse this manifest, rc 1)
P="$W/g1"; mkp "$P" <<'EOF'
[groups]
std = ["std", "fmt"]

[deps]
stdlib = ["std"]
EOF
run "$P" deps
if [ "$rc" -eq 0 ] && cmp -s "$P/lib/fmt.cyr" "$ROOT/lib/fmt.cyr" && lacks "$P" std; then
    ok "G1 [groups] std = [\"std\", \"fmt\"], stdlib = [\"std\"]: resolves as through 6.7.19 (fmt vendored, rc 0)"
else bad "G1 (rc=$rc lib=[$(libls "$P")]): $(head -2 "$P.err")"; fi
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

echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
[ "$pass" -ge 8 ] || { echo "FAIL: $G: only $pass axes ran (floor 8)"; exit 1; }
echo "PASS: $G — a [features] entry listing its own name turns on the optional dep of that name; other cycles still end"
