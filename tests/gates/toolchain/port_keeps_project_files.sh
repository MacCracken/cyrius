#!/bin/sh
# port_keeps_project_files.sh — `cyrius port` keeps the project it ports, and what it scaffolds
# builds, benches and audits clean.
#
# 6.7.20 (issues/archived/2026-11-08-cyrius-port-clobbers-project-docs-and-omits-bench.md, filed from the
# tanmatra port, met again by pravash, ushma and soorat). MEASURED on 6.7.19 with this gate's
# fixture (a Rust crate with VERSION 1.3.0, CLAUDE.md, roadmap, state, both workflows, a .gitignore
# ignoring Cargo.lock, and a target/):
#   * CLAUDE.md, docs/development/{roadmap,state}.md, .github/workflows/{ci,release}.yml were
#     written over with templates (every port write was `_rw`, never skip-if-exists);
#   * cyrius.cyml said `version = "0.1.0"` and state.md **0.1.0** beside VERSION 1.3.0 (the
#     scaffold's own release.yml then fails its version check on the first tag);
#   * `[test] stdlib = ["assert"]`: `cyrius bench` rc 1 (`undefined function 'bench_new'`) and
#     `cyrius audit` rc 1 (`6 undocumented public fns`, the templates' stub fns);
#   * `--dry-run` said "src/, project manifests, tests/, benches/ etc.": no overwrite, no target/;
#   * the .gitignore report said "Appended /rust-old/ and /build/" for /rust-old/target/, and the
#     crate's `Cargo.lock` line kept rust-old/Cargo.lock — the parity oracle's lock — ignored.
# Now every template file is written only when absent (a skip line names each kept one); an
# existing ci.yml / release.yml moves to rust-old/.github/workflows/ (GitHub does not run it there:
# a crate's release.yml publishes on every tag) and the Cyrius one is written; the manifest reads
# `${file:VERSION}` (VERSION written only when absent) and state.md / the roadmap's M0 say its
# number — and every version the roadmap names follows it (6.7.20 review: lines still said v0.1.0 /
# v0.2.0 beside an M0 of v1.3.0; the stability target is {NEXT_MAJOR}, the major after VERSION; init
# in place, its CHANGELOG too); `[test] stdlib` carries bench; every template fn has a doc comment (init's too); the dry
# run lists each moved name (target/ with its `cargo clean` note), each move-aside and each path as
# create / skip / append; the .gitignore report names its lines, and `!/<old>/<lock>` is appended
# for a moved lock file the .gitignore ignores (git's matching rules, checked against git itself).
#
# Hermetic: a mktemp CYRIUS_HOME holding the CLI, cyrius-init, cyrfmt, cyrlint and cyrdoc built
# FROM SOURCE, the tree's compiler ($CYCC, else build/cycc), lib/ and the init templates; HOME and
# git config are throwaway. Rows: K (dry run), P (port), B (bench / audit), V (VERSION), L (lock
# negation vs git check-ignore), Y (python arm), M (a refused move undone), Z (the scaffolder lints
# clean), I (init scaffolds audit clean).
#
# Mutation ledger (MEASURED: the gate copied into a scratch tree holding the mutant source, CYCC the
# tree's compiler):
#   the 6.7.19 programs/cyrius-init.cyr + templates                      -> 54 of 98 RED
#   `_port_rw` writes without its exists probe                           -> P2-P7, V8 RED
#   the workflows written in place (no move aside)                       -> P8 x2, P9, Y4 RED
#   `_gi_ignores` answering 1 for every pattern                          -> L4 L5 L6 L11 L13 L15 RED
#   `_gi_class` reading every `[` as a literal                           -> L12 L14 RED (x2 each)
#   the templates' fn doc comments removed                               -> B3 B4 I1 I2 RED
#   cyrius-cyml-port back to `stdlib = ["assert"]`                       -> P12 B1 B2 RED
#   `_port_move` dropping a refused rename (59994ee0a, rc 0)             -> M1-M5 RED
#   programs/cyrius-init.cyr before its lint cleanup (8 warnings, 2 deferrals) -> Z1 Z2 RED
#   the move list without build.rs, .cargo/, uv.lock (85eed5c5e)        -> K12 K13 P19 Y6 Y7 Y8 RED
#   the roadmap / changelog templates and cyrius-init.cyr at 5cdead16f (M0 the only {VERSION}; v0.1.0,
#   v0.2.0, v0.3.0, v1.0 hard-coded)                                      -> V10 V11 V12 V13 RED
# Written pipefail-safe (no `cmd; x=$?` after a failing command), and listed in
# gates_verdict_under_pipefail.sh so it stays so.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
G=port_keeps_project_files
command -v git >/dev/null 2>&1 || { echo "SKIP: $G: git not found (rows L and P's git checks need it)"; exit 77; }
[ -x "$CC" ] || { echo "FAIL: $G: $CC is not built"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'chmod -R u+w "$W" 2>/dev/null || true; rm -rf "$W"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
is()  { if [ "$2" = "$3" ]; then ok "$1 ($3)"; else bad "$1 — expected $2, got $3"; fi; }
V=$(tr -d '[:space:]' < "$ROOT/VERSION")

# ── the home: every tool built from this tree ──────────────────────────────────────────────────
H="$W/home"; B="$H/versions/$V/bin"
mkdir -p "$B" "$H/versions/$V/lib" "$H/versions/$V/programs" "$H/deps" "$W/uh"
cp -r "$ROOT/lib/." "$H/versions/$V/lib/"
cp -r "$ROOT/programs/cyrius-init-templates" "$H/versions/$V/programs/"
cp "$CC" "$B/cycc"
build() {   # build <source> <out>
    "$CC" < "$1" > "$2" 2> "$W/build.err" || { echo "FAIL: $G: $1 did not compile"; sed 's/^/    /' "$W/build.err"; exit 1; }
    [ -s "$2" ] || { echo "FAIL: $G: $1 compiled to an empty file"; exit 1; }
    chmod +x "$2"
}
build cbt/cyrius.cyr "$B/cyrius"
build programs/cyrius-init.cyr "$B/cyrius-init"
for t in cyrfmt cyrlint cyrdoc; do build "programs/$t.cyr" "$B/$t"; done
printf '%s\n' "$V" > "$H/current"; ln -s "$B" "$H/bin"; ln -s "$H/versions/$V/lib" "$H/lib"
export CYRIUS_HOME="$H" HOME="$W/uh" CYRIUS_VER="$V" PATH="$B:$PATH"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/gitconfig"
printf '[user]\n\tname = gate\n\temail = gate@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$W/gitconfig"
CY="$B/cyrius"

# A Rust crate that already has its documents, workflows and VERSION — the filed shape.
mkfull() {
    mkdir -p "$1/src" "$1/docs/development" "$1/docs/guides" "$1/.github/workflows" "$1/target/debug"
    printf '[package]\nname = "demo"\nversion = "1.3.0"\n' > "$1/Cargo.toml"
    printf '# @generated by Cargo\nversion = 3\n' > "$1/Cargo.lock"
    printf '1.3.0\n' > "$1/VERSION"
    printf '# demo — the porter'"'"'s own rules\n' > "$1/CLAUDE.md"
    printf '# demo roadmap\n- M7 shipped\n' > "$1/docs/development/roadmap.md"
    printf '# demo state\n1.3.0 shipped\n' > "$1/docs/development/state.md"
    printf '# getting started (ours)\n' > "$1/docs/guides/getting-started.md"
    printf 'name: rust-ci\non: [push]\n' > "$1/.github/workflows/ci.yml"
    printf 'name: publish\non:\n  push:\n    tags: ["*"]\n' > "$1/.github/workflows/release.yml"
    printf '/target\nCargo.lock\n' > "$1/.gitignore"
    printf 'pub fn a() -> i32 { 1 }\n' > "$1/src/lib.rs"
    printf 'build output\n' > "$1/target/debug/blob"
    printf 'fn main() {}\n' > "$1/build.rs"; mkdir -p "$1/.cargo"; printf '[build]\n' > "$1/.cargo/config.toml"
}
commit() { ( cd "$1" && git init -q . && git add -A && git commit -qm base ); }
snap() { ( cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort | xargs cksum ); }
has() { if grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1 — no line with: $2"; fi; }
hasnt() { if grep -qF -- "$2" "$3"; then bad "$1 — found: $2"; else ok "$1"; fi; }

# ── K: the dry run names every move, move-aside, create and skip, and writes nothing ──────────
echo "K — cyrius port --dry-run on a project with its own documents:"
P="$W/k/demo"; mkdir -p "$W/k"; mkfull "$P"; commit "$P"
snap "$P" > "$W/k.before"
rc=0; ( cd "$P" && "$CY" port --dry-run . ) > "$W/k.out" 2>&1 || rc=$?; is "K1 the dry run exits 0" 0 "$rc"
snap "$P" > "$W/k.after"
if cmp -s "$W/k.before" "$W/k.after"; then ok "K2 the dry run wrote nothing"; else bad "K2 the dry run changed the tree"; fi
has "K3 target/ is listed with the cargo clean note" '  target/  (cargo'"'"'s build output: `cargo clean` first avoids moving it)' "$W/k.out"
grep -qx "  Cargo.lock" "$W/k.out" && ok "K4 Cargo.lock is listed as moving" || bad "K4 Cargo.lock is listed as moving"
grep -qx '  src/' "$W/k.out" && ok "K5 src/ is listed as moving" || bad "K5 src/ is listed as moving"
for f in CLAUDE.md docs/development/roadmap.md docs/development/state.md docs/guides/getting-started.md; do
    grep -qx "  skip    $f" "$W/k.out" && ok "K6 skip $f" || bad "K6 skip $f"
done
has "K7 VERSION kept, its number shown" '  skip    VERSION                          (1.3.0 ' "$W/k.out"
has "K8 the workflows' move aside is announced" 'Would move aside to rust-old/.github/workflows/' "$W/k.out"
grep -qx '  .github/workflows/release.yml' "$W/k.out" && ok "K9 release.yml listed for the move aside" || bad "K9 release.yml listed for the move aside"
has "K10 the .gitignore append names the lock negation" '!/rust-old/Cargo.lock)' "$W/k.out"
grep -q '^  create  src/main.cyr ' "$W/k.out" && ok "K11 src/main.cyr marked create" || bad "K11 src/main.cyr marked create"
grep -qx "  build.rs" "$W/k.out" && ok "K12 build.rs is listed as moving" || bad "K12 build.rs is listed as moving"
grep -qx "  .cargo/" "$W/k.out" && ok "K13 .cargo/ is listed as moving" || bad "K13 .cargo/ is listed as moving"

# ── P: the port keeps the porter's files and moves the old workflows aside ─────────────────────
echo "P — cyrius port on the same project:"
for f in CLAUDE.md VERSION docs/development/roadmap.md docs/development/state.md docs/guides/getting-started.md \
         .github/workflows/ci.yml .github/workflows/release.yml; do
    mkdir -p "$W/orig/$(dirname "$f")"; cp "$P/$f" "$W/orig/$f"
done
rc=0; ( cd "$P" && "$CY" port . ) > "$W/p.out" 2>&1 || rc=$?; is "P1 the port exits 0" 0 "$rc"
n=2
for f in CLAUDE.md VERSION docs/development/roadmap.md docs/development/state.md docs/guides/getting-started.md; do
    if cmp -s "$W/orig/$f" "$P/$f"; then ok "P$n $f byte-identical"; else bad "P$n $f was rewritten"; fi
    n=$((n+1))
done
has "P7 each kept file is named" '  skip: CLAUDE.md (already exists, kept)' "$W/p.out"
for f in ci.yml release.yml; do
    if cmp -s "$W/orig/.github/workflows/$f" "$P/rust-old/.github/workflows/$f"; then ok "P8 the old $f is under rust-old/.github/workflows/"
    else bad "P8 the old $f is not under rust-old/.github/workflows/"; fi
done
has "P9 the move is reported" 'Moved .github/workflows/release.yml to rust-old/.github/workflows/release.yml' "$W/p.out"
has "P10 the Cyrius release.yml is in place" 'Verify version consistency' "$P/.github/workflows/release.yml"
is "P11 the manifest reads VERSION" 1 "$(grep -cx 'version = "${file:VERSION}"' "$P/cyrius.cyml")"
is "P12 [test] stdlib carries bench" 1 "$(grep -cx 'stdlib = \["assert", "bench"\]' "$P/cyrius.cyml")"
has "P13 the .gitignore report names its lines" \
    'Appended /rust-old/target/, /rust-old/**/__pycache__/, /build/ and !/rust-old/Cargo.lock to the existing .gitignore' "$W/p.out"
hasnt "P14 no 'Appended /rust-old/ and /build/'" 'Appended /rust-old/ and /build/' "$W/p.out"
rc=0; ( cd "$P" && git check-ignore -q rust-old/Cargo.lock ) || rc=$?; is "P15 rust-old/Cargo.lock is not ignored (git: 1)" 1 "$rc"
rc=0; ( cd "$P" && git check-ignore -q rust-old/target/debug/blob ) || rc=$?; is "P16 rust-old/target/ is still ignored (git: 0)" 0 "$rc"
is "P17 the porter's own Cargo.lock line is kept" 1 "$(grep -cx 'Cargo.lock' "$P/.gitignore")"
[ -f "$P/rust-old/target/debug/blob" ] && ok "P18 target/ moved with the tree" || bad "P18 target/ moved with the tree"
if [ -f "$P/rust-old/build.rs" ] && [ -f "$P/rust-old/.cargo/config.toml" ] && [ ! -e "$P/build.rs" ]; then ok "P19 build.rs and .cargo/ moved with the crate"
else bad "P19 build.rs and .cargo/ moved with the crate"; fi

# ── B: what the port scaffolded benches and audits clean ───────────────────────────────────────
echo "B — cyrius bench / cyrius audit on the fresh port:"
rc=0; ( cd "$P" && "$CY" bench ) > "$W/b1.out" 2>&1 || rc=$?; is "B1 cyrius bench exits 0" 0 "$rc"
hasnt "B2 no undefined bench fn" "undefined function 'bench_new'" "$W/b1.out"
rc=0; ( cd "$P" && "$CY" audit ) > "$W/b3.out" 2>&1 || rc=$?; is "B3 cyrius audit exits 0" 0 "$rc"
has "B4 audit: docs complete" 'ok: docs complete' "$W/b3.out"

# ── V: VERSION — written when absent; state.md and the roadmap say the project's number ───────
echo "V — VERSION and the documents that state it:"
P2="$W/v/bare"; mkdir -p "$P2/src"; printf '[package]\nname = "bare"\n' > "$P2/Cargo.toml"; printf 'fn main() {}\n' > "$P2/src/main.rs"
( cd "$P2" && "$CY" port --dry-run . ) > "$W/v1.out" 2>&1
grep -q '^  create  VERSION ' "$W/v1.out" && ok "V1 the dry run marks VERSION create" || bad "V1 the dry run marks VERSION create"
rc=0; ( cd "$P2" && "$CY" port . ) > "$W/v2.out" 2>&1 || rc=$?; is "V2 the port exits 0" 0 "$rc"
is "V3 VERSION written as the template's" "0.1.0" "$(tr -d '[:space:]' < "$P2/VERSION" 2>/dev/null)"
is "V4 state.md says it" 1 "$(grep -c '^\*\*0\.1\.0\*\* — ported from Rust' "$P2/docs/development/state.md")"
P3="$W/v/versioned"; mkdir -p "$P3/src"; printf '[package]\nname = "vv"\n' > "$P3/Cargo.toml"; printf 'fn main() {}\n' > "$P3/src/main.rs"
printf '2.5.0\n' > "$P3/VERSION"
rc=0; ( cd "$P3" && "$CY" port . ) > "$W/v5.out" 2>&1 || rc=$?; is "V5 the port exits 0" 0 "$rc"
is "V6 state.md says VERSION's number" 1 "$(grep -c '^\*\*2\.5\.0\*\* — ported from Rust' "$P3/docs/development/state.md")"
is "V7 the roadmap's M0 says it" 1 "$(grep -c '^### M0 — Port scaffold (v2\.5\.0)' "$P3/docs/development/roadmap.md")"
is "V8 VERSION kept" "2.5.0" "$(tr -d '[:space:]' < "$P3/VERSION")"
is "V9 state.md lists bench in the test stdlib" 1 "$(grep -c '(`\[test\] stdlib`, test / bench / fuzz builds only) — assert, bench$' "$P3/docs/development/state.md")"
# V10-V13 (the 6.7.20 review): the roadmap (and init's CHANGELOG) say no version but the project's — its M1 / M2 name no
# number, its stability target is the major after VERSION ({NEXT_MAJOR}); a 0.x project's still reads v1.0
is "V10 a VERSION 2.5.0 port's roadmap names no 0.x version" 0 "$(grep -c 'v0\.' "$P3/docs/development/roadmap.md")"
is "V11 ... its criteria are the next major's, defined before tagging VERSION" "1 1 1" \
    "$(grep -c '^## v3\.0 criteria$' "$P3/docs/development/roadmap.md") $(grep -c '^_Define before tagging v2\.5\.0:_$' "$P3/docs/development/roadmap.md") $(grep -c '^- \[ \] CHANGELOG complete from v2\.5\.0 onward$' "$P3/docs/development/roadmap.md")"
is "V12 a port with no VERSION: the roadmap's M0 v0.1.0, its target v1.0, M1 the next release" "1 1 1" \
    "$(grep -c '^### M0 — Port scaffold (v0\.1\.0)' "$P2/docs/development/roadmap.md") $(grep -c '^## v1\.0 criteria$' "$P2/docs/development/roadmap.md") $(grep -c '^### M1 — Surface parity (next release)$' "$P2/docs/development/roadmap.md")"
P4="$W/v/inplace"; mkdir -p "$P4"; printf '3.0.0\n' > "$P4/VERSION"
rc=0; ( cd "$P4" && "$CY" init . ) > "$W/v13.out" 2>&1 || rc=$?
is "V13 init in place keeps VERSION 3.0.0: state.md, the roadmap's M0, its v4.0 target and CHANGELOG.md say it, no 0.x" "0 1 1 1 1 0" \
    "$rc $(grep -c '^\*\*3\.0\.0\*\* — scaffolded' "$P4/docs/development/state.md") $(grep -c '^### M0 — Scaffold (v3\.0\.0)' "$P4/docs/development/roadmap.md") $(grep -c '^## v4\.0 criteria$' "$P4/docs/development/roadmap.md") $(grep -c '^## \[3\.0\.0\]$' "$P4/CHANGELOG.md") $(cat "$P4/docs/development/roadmap.md" "$P4/CHANGELOG.md" | grep -c '0\.1\.0\|v0\.')"

# ── L: `!/<old>/Cargo.lock` exactly when the .gitignore ignores the moved lock (git decides) ──
echo "L — the lock negation follows git's own matching:"
lrow() {   # lrow <id> <negation expected 0|1> <.gitignore body> [nolock]
    # The expectation is git's own: a scratch repo with this .gitignore and a rust-old/Cargo.lock.
    o="$W/l/$1.oracle"; mkdir -p "$o/rust-old"; printf '%b' "$3" > "$o/.gitignore"; : > "$o/rust-old/Cargo.lock"
    ( cd "$o" && git init -q . ); gi=0; ( cd "$o" && git check-ignore -q rust-old/Cargo.lock ) || gi=$?; g=$((1 - gi))
    [ "${4:-}" = nolock ] && g=0
    is "$1 the row's expectation is git's (\"$3\")" "$2" "$g"
    d="$W/l/$1"; mkdir -p "$d/src"; printf '[package]\nname = "l"\n' > "$d/Cargo.toml"; printf 'fn main() {}\n' > "$d/src/main.rs"
    [ "${4:-}" = nolock ] || printf 'version = 3\n' > "$d/Cargo.lock"
    printf '%b' "$3" > "$d/.gitignore"
    ( cd "$d" && git init -q . && "$CY" port . > "$W/l.$1.out" 2>&1 ) || { bad "$1 port failed"; sed 's/^/    /' "$W/l.$1.out"; return; }
    is "$1 negation line present" "$2" "$(grep -cx '!/rust-old/Cargo.lock' "$d/.gitignore")"
    if [ "${4:-}" != nolock ]; then
        rc=0; ( cd "$d" && git check-ignore -q rust-old/Cargo.lock ) || rc=$?; is "$1 git: rust-old/Cargo.lock not ignored" 1 "$rc"
    fi
}
lrow L1 1 'Cargo.lock\n'
lrow L2 1 '**/Cargo.lock\n'
lrow L3 1 '*.lock\n'
lrow L4 0 '/Cargo.lock\n'
lrow L5 0 'Cargo.lock\n!Cargo.lock\n'
lrow L6 0 '# Cargo.lock\n'
lrow L7 1 '*/Cargo.lock\n'
lrow L8 1 'Cargo.lock \r\n'
lrow L9 0 'Cargo.lock\n' nolock
lrow L10 1 'rust-old/**\n'
lrow L11 0 'Cargo.lock/\n'
lrow L12 1 '[Cc]argo.lock\n'
lrow L13 0 'Cargo.loc[!k]\n'
lrow L14 1 'Cargo.lo[a-z]k\n'
lrow L15 0 'Cargo.lock[\n'

# ── Y: the python arm — its workflows and an ignored poetry.lock, in python-old/ ───────────────
echo "Y — a Python project:"
Y="$W/y/pp"; mkdir -p "$Y/src/pkg" "$Y/.github/workflows"
printf '[project]\nname = "pp"\nversion = "0.4.0"\n' > "$Y/pyproject.toml"; printf 'def a():\n    return 1\n' > "$Y/src/pkg/a.py"
printf 'lock\n' > "$Y/poetry.lock"; printf 'uv\n' > "$Y/uv.lock"; printf 'poetry.lock\n*.lock\n__pycache__/\n' > "$Y/.gitignore"
printf 'name: py-ci\n' > "$Y/.github/workflows/ci.yml"
rc=0; ( cd "$Y" && git init -q . && "$CY" port --language=python . ) > "$W/y.out" 2>&1 || rc=$?; is "Y1 the port exits 0" 0 "$rc"
is "Y2 the poetry.lock negation" 1 "$(grep -cx '!/python-old/poetry.lock' "$Y/.gitignore")"
rc=0; ( cd "$Y" && git check-ignore -q python-old/poetry.lock ) || rc=$?; is "Y3 git: python-old/poetry.lock not ignored" 1 "$rc"
is "Y4 the old ci.yml under python-old/.github/workflows/" "name: py-ci" "$(cat "$Y/python-old/.github/workflows/ci.yml" 2>/dev/null)"
is "Y5 no Rust vocabulary in the appended .gitignore" 0 "$(grep -ci rust "$Y/.gitignore")"
is "Y6 the uv.lock negation (uv.lock moves with the project)" 1 "$(grep -cx '!/python-old/uv.lock' "$Y/.gitignore")"
rc=0; ( cd "$Y" && git check-ignore -q python-old/uv.lock ) || rc=$?; is "Y7 git: python-old/uv.lock not ignored" 1 "$rc"
if [ -f "$Y/python-old/uv.lock" ] && [ ! -e "$Y/uv.lock" ]; then ok "Y8 uv.lock moved into python-old/"; else bad "Y8 uv.lock moved into python-old/"; fi

# ── M: a name the OS will not move stops the port with the project as it was ──────────────────
# benches/ without write permission cannot be renamed (its `..` entry must change); 6.7.19 dropped
# the refusal, printed "Moved Rust to rust-old/" and scaffolded around the half-moved tree, rc 0.
echo "M — a refused move is named and undone:"
if [ "$(id -u)" = 0 ]; then
    echo "  SKIP: M rows (root ignores the directory permission that makes the rename fail)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    M="$W/m/mv"; mkdir -p "$M/src" "$M/benches"; printf '[package]\nname = "mv"\n' > "$M/Cargo.toml"
    printf 'fn main() {}\n' > "$M/src/main.rs"; printf 'x\n' > "$M/benches/b.rs"; chmod 555 "$M/benches"
    snap "$M" > "$W/m.before"
    rc=0; ( cd "$M" && "$CY" port . ) > "$W/m.out" 2>&1 || rc=$?; is "M1 the port exits 1" 1 "$rc"
    has "M2 the refused name is named" 'error: cannot move benches to rust-old/benches' "$W/m.out"
    has "M3 and the undo is said" 'nothing was ported' "$W/m.out"
    hasnt "M4 no 'Moved Rust to rust-old/'" 'Moved Rust to rust-old/' "$W/m.out"
    snap "$M" > "$W/m.after"
    if cmp -s "$W/m.before" "$W/m.after" && [ ! -e "$M/rust-old" ]; then ok "M5 the project is as it was (src/ back, no rust-old/)"
    else bad "M5 the project changed: $(diff "$W/m.before" "$W/m.after" | head -3 | tr '\n' ' ')"; fi
    chmod 755 "$M/benches"
fi

# ── I: `cyrius init`'s scaffolds share the templates — both shapes audit clean ─────────────────
echo "I — cyrius init scaffolds audit clean:"
mkdir -p "$W/i"
rc=0; ( cd "$W/i" && "$CY" init ib >/dev/null 2>&1 && cd ib && "$CY" audit ) > "$W/i1.out" 2>&1 || rc=$?; is "I1 init --bin: cyrius audit exits 0" 0 "$rc"
rc=0; ( cd "$W/i" && "$CY" init --lib il >/dev/null 2>&1 && cd il && "$CY" audit ) > "$W/i2.out" 2>&1 || rc=$?; is "I2 init --lib: cyrius audit exits 0" 0 "$rc"
is "I3 init's state.md says VERSION's number" 1 "$(grep -c '^\*\*0\.1\.0\*\* — scaffolded' "$W/i/ib/docs/development/state.md")"

# ── Z: the scaffolder's own source lints clean (no gate lints programs/; 6.7.20 left it at 0) ──
echo "Z — programs/cyrius-init.cyr lints clean:"
"$B/cyrlint" "$ROOT/programs/cyrius-init.cyr" > "$W/z.out" 2>&1 || true
is "Z1 0 warnings" 1 "$(grep -cx '0 warnings' "$W/z.out")"
is "Z2 0 untracked deferrals" 1 "$(grep -cx '0 untracked deferrals' "$W/z.out")"

total=$((pass+fail))
[ "$total" -ge 90 ] || { echo "FAIL: $G: only $total checks ran (floor 90)"; exit 1; }
if [ "$fail" -ne 0 ]; then echo "FAIL: $G — $fail of $total checks failed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G ($pass checks)"
