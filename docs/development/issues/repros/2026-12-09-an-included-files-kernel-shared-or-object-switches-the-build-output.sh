#!/bin/sh
# Repro: a top-level `kernel;`, `shared;` or `object;` in an INCLUDED file switches the whole build's output, and the
# build prints OK with no word about it. m.cyr includes dep.cyr and exits 7; only dep.cyr changes between rows.
#   x86_64: a plain dep gives an x86-64 executable (exit 7); `kernel;` an i386 multiboot image, `shared;` a shared
#   object and `object;` a relocatable, each `OK` at exit 0 and none of them runnable.
#   aarch64: `kernel;` gives a bare-metal image, one RWE LOAD at 0x40000000, that qemu-aarch64 still runs to exit 7.
#   A path dep's module through `cyrius build` and a manifest switches it the same way.
# The entry's own `kernel;` (the documented use) is the control. Everything is written under build/upstream-repros/
# of this tree. Needs `cyrius` 6.7.18 on PATH, file and readelf; the aarch64 rows run when qemu-aarch64 is on PATH.
# Columns: the build's exit status, its count of lines holding `warning` or `error`, its verdict, the output's type
# (aarch64: its LOAD segments), and the output's exit status when run (aarch64: under qemu-aarch64).
# Exits 1 while the defect is present (an included declaration switched a build that exited 0 with no warning or
# error line), 0 once each such build is refused or warned.
#
# Run it from any directory (it finds the tree from its own path):
#   sh 2026-12-09-an-included-files-kernel-shared-or-object-switches-the-build-output.sh; echo $?
set -u
ulimit -c 0 2>/dev/null
root=$(cd "$(dirname "$0")/../../../.." && pwd)
W=$root/build/upstream-repros/include-mode-switch
rm -rf "$W"
mkdir -p "$W" || exit 2
cd "$W" || exit 2
cyrius --version | head -1
printf 'include "dep.cyr"\nsyscall(60, 7);\n' > m.cyr
silent=0
# dep <mode>: write dep.cyr, declaring <mode> first unless it is `none`
dep() {
    if [ "$1" = none ]; then printf 'fn dep_f(): i64 { return 1; }\n' > dep.cyr
    else printf '%s;\nfn dep_f(): i64 { return 1; }\n' "$1" > dep.cyr; fi
}
# loads: each LOAD segment of ./out as its address and flags (readelf splits "R E" into two fields)
loads() {
    readelf -lW out \
        | awk '/LOAD/ { f = ""; for (i = 7; i < NF; i++) f = f $i; printf "%sLOAD %s %s", s, $3, f; s = ", " }' \
        | sed 's/0x0*/0x/g'
}
# row <label> <runner> <cyrius build args...>: build into ./out, run it, print one line; brc and said stay set
row() {
    label=$1; runner=$2; shift 2
    rm -f out
    cyrius build "$@" > build.log 2>&1
    brc=$?
    said=$(grep -c -e 'warning' -e 'error' build.log)
    verdict=$(grep -o -e 'OK ([0-9]* bytes)' -e 'FAILED' build.log | head -1)
    if [ ! -f out ]; then kind="no output"; run="-"
    else
        if [ "$runner" = qemu ]; then kind=$(loads); sh -c 'qemu-aarch64 ./out; exit $?' > /dev/null 2>&1
        else kind=$(file -b out | cut -d, -f1-2); sh -c './out; exit $?' > /dev/null 2>&1; fi
        run=$?
    fi
    printf '%-23s rc %s  diag %s  %-16s  %-37s  run %s\n' "$label" "$brc" "$said" "$verdict" "$kind" "$run"
}
for mode in none kernel shared object; do
    dep "$mode"
    row "x86_64 dep.cyr $mode" native m.cyr out
    [ "$mode" != none ] && [ "$brc" -eq 0 ] && [ "$said" -eq 0 ] && silent=$((silent + 1))
done
printf 'kernel;\nsyscall(60, 7);\n' > entry.cyr
row "x86_64 entry kernel" native entry.cyr out
if command -v qemu-aarch64 > /dev/null 2>&1; then
    for mode in none kernel; do
        dep "$mode"
        row "aarch64 dep.cyr $mode" qemu --aarch64 m.cyr out
        [ "$mode" = kernel ] && [ "$brc" -eq 0 ] && [ "$said" -eq 0 ] && silent=$((silent + 1))
    done
fi
# The same through the package manager: a path dep whose module declares `shared;`.
mkdir -p dd/dist app
printf 'shared;\nfn dd_f(): i64 { return 1; }\n' > dd/dist/dd.cyr
cat > app/cyrius.cyml <<'EOF'
[package]
name = "app"
version = "0.0.1"
language = "cyrius"
cyrius = "6.7.18"

[build]
entry = "main.cyr"
output = "out"

[deps.dd]
path = "../dd"
modules = ["dist/dd.cyr"]
EOF
printf 'include "lib/dd.cyr"\nsyscall(60, 7);\n' > app/main.cyr
cd app || exit 2
row "x86_64 path dep shared" native
[ "$brc" -eq 0 ] && [ "$said" -eq 0 ] && silent=$((silent + 1))
cd ..
echo "silent switches: $silent"
if [ "$silent" -gt 0 ]; then
    echo "repro: DEFECT PRESENT (an included file's mode declaration switched the build output, and the build said OK)"
    exit 1
fi
echo "repro: fixed (each included mode declaration was refused or warned)"
exit 0
