#!/bin/sh
# Repro: a resolve that owes a cyrius.lock write (a named dep resolved) re-hashes every lib/*.cyr, so a lib/ file
# outside this resolve's footprint that was edited by hand has its edited bytes stamped into the lock. The same run
# prints "lib/ and cyrius.lock keep it" for that file. Before the resolve, `cyrius deps --verify` and
# `cyrius deps --locked` both fail on the edit; after it, both pass. Only a --locked that also names the edited file's
# own feature (row A) still fails.
#
# A throwaway CYRIUS_HOME (a copy of the installed pin's lib/, its bin/ linked) and two file:// git origins, all under
# build/upstream-repros/ of this tree. Nothing under ~/.cyrius is written. Needs `cyrius` 6.7.18 on PATH and git.
#   A  `cyrius build --features fa` with lib/bb.cyr (feature fb's module) edited: bb's row takes the edited hash.
#   B  control: a default build that resolves no named dep (no lock write owed): the lock is unchanged.
#   C  no features: a stdlib leaf dropped from [deps] stdlib, still in lib/ and edited, beside plain named deps: the
#      leaf's row takes the edited hash. The program includes lib/vec.cyr, so the build compiles the edited file.
# Exits 1 while the defect is present (A or C re-stamps), 0 once neither does.
#
# Run it from any directory (it finds the tree from its own path):
#   sh 2026-12-09-deps-relocks-an-edited-lib-file-outside-the-footprint.sh; echo $?
set -u
V=6.7.18
root=$(cd "$(dirname "$0")/../../../.." && pwd)
W=$root/build/upstream-repros/deps-relocks-edited-out-of-footprint
SRC=${CYRIUS_HOME:-$HOME/.cyrius}/versions/$V
[ -d "$SRC/lib" ] && [ -d "$SRC/bin" ] || { echo "repro: cyrius $V is not installed at $SRC"; exit 2; }
rm -rf "$W"
H=$W/home
mkdir -p "$H/versions/$V" "$H/deps" "$W/nohome" || exit 2
cp -r "$SRC/lib" "$H/versions/$V/lib" || exit 2
ln -s "$SRC/bin" "$H/versions/$V/bin"
ln -s "$H/versions/$V/bin" "$H/bin"
ln -s "$H/versions/$V/lib" "$H/lib"
printf '%s\n' "$V" > "$H/current"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/gitconfig" GIT_ALLOW_PROTOCOL=file
printf '[user]\n\tname = r\n\temail = r@example.invalid\n[init]\n\tdefaultBranch = main\n' > "$W/gitconfig"
for d in aa bb; do
    mkdir -p "$W/o/$d/dist"
    printf 'fn %s_f(): i64 { return 1; }\n' "$d" > "$W/o/$d/dist/$d.cyr"
    ( cd "$W/o/$d" && git init -q . && git add -A && git commit -qm v1 && git tag 1.0.0 ) || exit 2
done
P=$W/p
mkdir -p "$P"
cat > "$P/cyrius.cyml" <<EOF
[package]
name = "restamp"
version = "0.0.1"
language = "cyrius"
cyrius = "$V"

[build]
entry = "main.cyr"
output = "build/main"

[deps]
stdlib = ["syscalls", "alloc"]

[deps.aa]
git = "file://$W/o/aa"
tag = "1.0.0"
modules = ["dist/aa.cyr"]
optional = true

[deps.bb]
git = "file://$W/o/bb"
tag = "1.0.0"
modules = ["dist/bb.cyr"]
optional = true

[features]
default = []
fa = ["aa"]
fb = ["bb"]
EOF
printf 'syscall(SYS_EXIT, 0);\n' > "$P/main.cyr"
cy() { ( cd "$P" && HOME="$W/nohome" CYRIUS_HOME="$H" CYRIUS_NO_WARN_PIN_DRIFT=1 cyrius "$@" ); }
row() { grep "  lib/$1\$" "$P/cyrius.lock" | cut -c1-16; }
sha() { sha256sum "$P/lib/$1" | cut -c1-16; }
verify() { echo "   deps --verify: $(cy deps --verify 2>&1 | tail -1)"; }
locked() {
    cy deps --locked "$@" > "$W/locked.log" 2>&1
    lrc=$?
    echo "   deps --locked${*:+ $*}: rc $lrc"
    # its first line after the summary, each sha256 cut to 16 hex digits
    grep -v -e 'deps resolved' -e '^error:' "$W/locked.log" | head -1 \
        | sed -E 's/^ */     /; s/([0-9a-f]{16})[0-9a-f]{48}/\1.../g'
}
cyrius --version | head -1

echo "== A: cyrius deps --features fa,fb, then an edit of lib/bb.cyr (outside fa's footprint)"
cy deps --features fa,fb > "$W/a0.log" 2>&1 || { cat "$W/a0.log"; exit 2; }
a_row0=$(row bb.cyr)
printf '# edited\n' >> "$P/lib/bb.cyr"
echo "   lock row lib/bb.cyr: $a_row0   lib/bb.cyr now hashes: $(sha bb.cyr)"
verify; locked --features fa
echo "-- cyrius build --features fa"
cy build --features fa 2>&1 | grep -v '^compile ' | sed 's/^/   /'
a_row1=$(row bb.cyr)
echo "   lock row lib/bb.cyr: $a_row1   lib/bb.cyr last line: $(tail -1 "$P/lib/bb.cyr")"
verify; locked --features fa; locked --features fa,fb

echo "== B (control): a default build, no named dep resolved, with lib/aa.cyr edited"
cy deps --features fa,fb > /dev/null 2>&1
cp "$P/cyrius.lock" "$W/b.lock"
printf '# edited\n' >> "$P/lib/aa.cyr"
cy build > "$W/b.log" 2>&1
if cmp -s "$W/b.lock" "$P/cyrius.lock"; then echo "   cyrius.lock unchanged"
else echo "   cyrius.lock changed: lib/aa.cyr row $(row aa.cyr)"; fi
verify

echo "== C: no features; vec dropped from [deps] stdlib, kept in lib/ and edited; aa and bb plain named deps"
sed -i '/^optional = true$/d; /^\[features\]$/,$d' "$P/cyrius.cyml"
sed -i 's/stdlib = \["syscalls", "alloc"\]/stdlib = ["syscalls", "alloc", "vec"]/' "$P/cyrius.cyml"
rm -rf "$P/lib" "$P/cyrius.lock"
cy deps > "$W/c0.log" 2>&1 || { cat "$W/c0.log"; exit 2; }
sed -i 's/, "vec"\]/]/' "$P/cyrius.cyml"
c_row0=$(row vec.cyr)
printf 'fn vec_edited(): i64 { return 42; }\n' >> "$P/lib/vec.cyr"
printf 'include "lib/vec.cyr"\nsyscall(SYS_EXIT, vec_edited());\n' > "$P/main.cyr"
echo "   lock row lib/vec.cyr: $c_row0   lib/vec.cyr now hashes: $(sha vec.cyr)"
verify; locked
echo "-- cyrius build"
cy build 2>&1 | grep -v '^compile ' | sed 's/^/   /'
c_row1=$(row vec.cyr)
"$P/build/main"
echo "   build/main exits $? (42: it compiled the edited lib/vec.cyr)"
echo "   lock row lib/vec.cyr: $c_row1"
verify; locked

a_bad=0; [ "$a_row1" != "$a_row0" ] && a_bad=1
c_bad=0; [ "$c_row1" != "$c_row0" ] && c_bad=1
echo "A re-stamped: $a_bad; C re-stamped: $c_bad"
if [ "$a_bad" -eq 1 ] || [ "$c_bad" -eq 1 ]; then
    echo "repro: DEFECT PRESENT (an edited lib/ file outside the footprint was re-hashed into cyrius.lock)"
    exit 1
fi
echo "repro: fixed (each edited file outside the footprint kept its lock row)"
exit 0
