#!/bin/sh
# Windows: getenv reads a variable that is set and empty as unset, and one of 4,096 bytes or more as unset too.
# Builds one probe for x86_64 Linux and for PE in build/<this script's name>/ under the current directory and runs
# both with GE_EMPTY set and empty, GE_4095 and GE_4096 set to 4,095 and 4,096 `x`s, and GE_UNSET unset. Each line
# prints getenv's [found, length]; the PE build also prints GetEnvironmentVariableA(name, buf, 0) (reroute 0xF015),
# the size the API asks for, its NUL included, or 0 for a name that is not set.
# Usage: sh 2026-12-09-pe-getenv-reads-an-empty-value-as-unset.sh
# Needs `cyrius`, and `wine` for the PE run.
set -u
D=build/2026-12-09-pe-getenv-reads-an-empty-value-as-unset
mkdir -p "$D" && cd "$D" || exit 1
cat > genv.cyr <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
alloc_init();
var gbuf = alloc(16);
fn row(name): i64 {
    print(name, strlen(name));
    var v = getenv(name);
    if (v == 0) { print(" getenv: 0 -1", 13); }
    if (v != 0) { print(" getenv: 1 ", 11); fmt_int(strlen(v)); }
    #ifdef CYRIUS_TARGET_WIN
    print("  GetEnvironmentVariableA(name, buf, 0): ", 41);
    fmt_int(syscall(0xF015, name, gbuf, 0));
    #endif
    println("");
    return 0;
}
row("GE_EMPTY");
row("GE_4095");
row("GE_4096");
row("GE_UNSET");
syscall(SYS_EXIT, 0);
EOF
cyrius build genv.cyr genv 2>&1 | tail -1
cyrius build --win genv.cyr genv.exe 2>&1 | tail -1
X4095=$(printf '%4095s' '' | tr ' ' x)
echo "== x86_64 Linux"
env -u GE_UNSET GE_EMPTY= GE_4095="$X4095" GE_4096="${X4095}x" ./genv
command -v wine > /dev/null || { echo "no wine: the PE run is skipped"; exit 0; }
echo "== PE (wine)"
env -u GE_UNSET GE_EMPTY= GE_4095="$X4095" GE_4096="${X4095}x" wine ./genv.exe 2> /dev/null
