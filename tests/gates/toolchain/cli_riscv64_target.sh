#!/bin/sh
# Gate: `cyrius --riscv64` on x86_64 Linux builds, runs and tests riscv64 programs, and says by name what is missing (6.8.2).
#
# WHY. src/main_riscv64.cyr has been a compiler since 6.8.1, and the CLI had no way to ask for it. A second cross
# architecture also showed what one had hidden: a dep's `target = "x86_64"` was read as "not aarch64", so a riscv64 build
# took the x86_64 dep; and `cyrius run --aarch64` without qemu exited 127 with nothing printed.
#
# HOW. A bin/ of this tree's CLI, cycc, cycc_aarch64 and cycc_riscv64, all built here by $CYCC (default build/cycc), a
# throwaway home, and a small project. The rows that need a machine without qemu run the CLI in a mount namespace whose
# /usr/bin is a directory of this gate's.
#
#   B1 - B4  build: e_machine 243 and the label `[riscv64]`; the [build] keys of a manifest, its version, a -D and an
#            include beside the entry arrive as for x86_64; --pie
#   R1 - R2  run: the program's exit code, its arguments
#   T1 - T8  test, bench, fuzz, smoke, doctest, check, capacity, package: rc 0, each on a program of riscv64
#   D1 - D3  a manifest of three deps, one an architecture: each selector, and none, takes its own dep and no other
#   M1 - M3  no cycc_riscv64 beside the CLI: build, run and capacity name the file
#   E1 - E5  no qemu: --riscv64 and --aarch64 name the package, rc 127; a build, and a run for this host, need none; qemu
#            under Debian's -static name is used
#   X1 - X8  --riscv64 with every other selector is refused by name, nothing written; an unknown --target stays unknown
#   S1 - S4  soak runs what it builds, so a selector of another architecture is refused before anything compiles, and a
#            plain soak starts
#
# The riscv64-hosted CLI is win_cli_refuses_foreign_targets.sh's R rows.
# 77, by name, without qemu-riscv64 / qemu-aarch64 in /usr/bin or where the system refuses the namespace.
# CHANGELOG [6.8.2]
# mutant: x86_is_not_a64 cbt/deps/leaves.cyr _dep_target_matches "memeq(t, \"x86_64\", 6) == 1) { return arch == ARCH_X86; }" => "memeq(t, \"x86_64\", 6) == 1) { return arch != ARCH_AARCH64; }" -> "D1"
# mutant: rv_dep_unknown cbt/deps/leaves.cyr _dep_target_matches "memeq(t, \"riscv64\", 7) == 1) { return arch == ARCH_RISCV64; }" => "memeq(t, \"riscv64\", 7) == 1) { return 0; }" -> "D1"
# mutant: qemu_unchecked cbt/build.cyr _run_emulator "    emu = _cat2(emu, \"-static\");\n    if (file_exists(emu) == 1) { return emu; }\n" => "    return emu;\n" -> "E1"
# mutant: qemu_silent cbt/build.cyr _run_emulator "    _err(_cat2(" => "    strlen(_cat2(" -> "E1"
# mutant: no_static_name cbt/build.cyr _run_emulator "emu = _cat2(emu, \"-static\");" => "emu = _cat2(emu, \"-none\");" -> "E5"
# mutant: not_exclusive cbt/cli_args.cyr _tgt_row "    if (i == 1) { return \"--riscv64|" => "    if (i == 1) { return \"--rv64|" -> "X1"
# mutant: soak_cross cbt/cli_args.cyr _cli_verb_refuses "    if (streq(does, \"host\") == 1) {\n        if (_tgt_is_host(r) == 1) { return 0; }\n" => "    if (streq(does, \"host\") == 1) {\n        return 0;\n" -> "S1"
# mutant: label cbt/core.cyr arch_name "if (a == ARCH_RISCV64) { return \"riscv64\"; }" => "" -> "B1"
# mutant: capacity_no_cc cbt/commands/capacity.cyr cmd_capacity "    if (file_exists(cc) == 0) { _err_ctx(\"compiler not found\", cc); return 1; }\n" => "" -> "M3"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
G=cli_riscv64_target
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
for q in qemu-riscv64 qemu-aarch64; do
    [ -x /usr/bin/$q ] || { echo "SKIP: $G: /usr/bin/$q is not installed (package qemu-user)"; exit 77; }
done
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp"; exit 1; }
trap 'rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DEFINES CYRIUS_DCE CYRIUS_PIE CYRIUS_LOCAL CYRIUS_LOCKED 2> /dev/null || true
export HOME="$T/home" CYRIUS_HOME="$T/home/.cyrius" CYRIUS_RESOLVED=1 CYRIUS_TEST_TIMEOUT=60

mkdir -p "$T/cc" "$T/bin" "$T/bare" "$T/home" "$T/w"
# driver-names: the compilers of the three Linux architectures this CLI builds for
for d in main main_aarch64 main_riscv64; do
    drv_cc $d "$T/cc" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
done
cp "$CC" "$T/bin/cycc"
cp "$T/cc/main_aarch64" "$T/bin/cycc_aarch64"
cp "$T/cc/main_riscv64" "$T/bin/cycc_riscv64"
( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$T/bin/cyrius" 2> "$T/cli.err" ) && [ -s "$T/bin/cyrius" ] \
    || { echo "FAIL: $G: cbt/cyrius.cyr does not build: $(grep -m1 error "$T/cli.err" || true)"; exit 1; }
chmod +x "$T/bin/cyrius"
cp "$T/bin/cycc" "$T/bin/cyrius" "$T/bare/"

P="$T/p"
mkdir -p "$P/src" "$P/tests/smcyr" "$P/benches" "$P/fuzz"
cat > "$P/cyrius.cyml" << 'EOF'
[package]
name = "rvp"
version = "3.4.5"

[build]
entry = "src/keys.cyr"
output = "out/keys"
defines = ["FROM_MANIFEST"]
modules = ["src/module.cyr"]
EOF
echo 'fn beside(): i64 { return 7; }' > "$P/src/beside.cyr"
echo 'fn module_fn(): i64 { return 20; }' > "$P/src/module.cyr"
printf 'include "beside.cyr"\nsyscall(60, beside());\n' > "$P/src/hello.cyr"
# 20 from the module, 7 from the include beside the entry, 3 from the package version's first digit, 1 and 2 from the defines
cat > "$P/src/keys.cyr" << 'EOF'
include "beside.cyr"
var n = module_fn() + beside() + load8(CYRIUS_PKG_VERSION) - 48;
#ifdef FROM_MANIFEST
n = n + 1;
#endif
#ifdef FROM_LINE
n = n + 2;
#endif
syscall(60, n);
EOF
cp -r "$ROOT/lib" "$P/lib"
cat > "$P/src/args.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/args.cyr"
args_init();
var i = 1;
while (i < argc()) { syscall(1, 1, argv(i), strlen(argv(i))); syscall(1, 1, ";", 1); i = i + 1; }
syscall(60, argc());
EOF
# Every harness passes on riscv64 only: a verb that dropped the selector is red.
RVONLY='#ifdef CYRIUS_ARCH_RISCV64\nsyscall(60, 0);\n#endif\nsyscall(60, 1);\n'
printf 'include "lib/syscalls.cyr"\ninclude "lib/assert.cyr"\nvar rv = 0;\n#ifdef CYRIUS_ARCH_RISCV64\nrv = 1;\n#endif\nassert_eq(rv, 1, "a riscv64 program");\nvar r = assert_summary();\nsyscall(60, r);\n' > "$P/tests/a.tcyr"
printf "$RVONLY" > "$P/benches/b.bcyr"
printf "$RVONLY" > "$P/fuzz/f.fcyr"
printf "$RVONLY" > "$P/tests/smcyr/s.smcyr"
printf '# >>> #ifdef CYRIUS_ARCH_RISCV64\n# >>> syscall(60, 5);\n# >>> #endif\n# >>> syscall(60, 6);\n# === 5\nfn documented(): i64 { return 0; }\n' > "$P/src/doc.cyr"

# cy <args...>: the CLI in the project; stdout in $T/out, stderr in $T/err, the exit code in RC
CLI="$T/bin/cyrius"
cy() { RC=0; ( cd "$P" && "$CLI" "$@" ) > "$T/out" 2> "$T/err" < /dev/null || RC=$?; }
said() { sed 's/^/      /' "$T/out" "$T/err" | head -6; }
is() { # <row> <want> <got>
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted [$2], got [$3]"; said; fi
}
hex() { od -An -tx1 -j "$2" -N "$3" "$1" 2> /dev/null | tr -d ' \n' || true; }

echo "build:"
cy build --riscv64 src/hello.cyr hello
is "B1 an ELF of e_machine 243, and the label says so" "0 7f454c46 f300 1" \
    "$RC $(hex "$P/hello" 0 4) $(hex "$P/hello" 18 2) $(grep -c '^compile src/hello.cyr -> hello \[riscv64\] OK' "$T/out" || true)"
cy build --riscv64
rc=0; /usr/bin/qemu-riscv64 "$P/out/keys" || rc=$?
is "B2 entry, output, defines, modules, the version and an include beside the entry" "0 31" "$RC $rc"
cy build --riscv64 -D FROM_LINE src/keys.cyr keys2
rc=0; /usr/bin/qemu-riscv64 "$P/keys2" || rc=$?
is "B3 a -D, which stands in for the manifest's defines" "0 32" "$RC $rc"
cy build --riscv64 --pie src/hello.cyr pie
rc=0; /usr/bin/qemu-riscv64 "$P/pie" || rc=$?
is "B4 --pie: ET_DYN, and it runs" "0 0300 7" "$RC $(hex "$P/pie" 16 2) $rc"

echo "run:"
cy run --riscv64 src/hello.cyr
is "R1 the program's exit code" 7 "$RC"
cy run --riscv64 src/args.cyr one "two words" --three
is "R2 its arguments" "4 one;two words;--three;" "$RC $(cat "$T/out")"

echo "the other verbs:"
cy test --riscv64 tests/a.tcyr
is "T1 test" "0 1" "$RC $(grep -c '^1 passed, 0 failed' "$T/out" || true)"
cy bench --riscv64
is "T2 bench" "0 1" "$RC $(grep -c '^=== 1 passed, 0 failed ===' "$T/out" || true)"
cy fuzz --riscv64
is "T3 fuzz" "0 1" "$RC $(grep -c '^=== 1 passed, 0 failed ===' "$T/out" || true)"
cy smoke --riscv64
is "T4 smoke" "0 1" "$RC $(grep -c '^=== 1 passed, 0 failed ===' "$T/out" || true)"
cy doctest --riscv64 src/doc.cyr
is "T5 doctest" "0" "$RC"
cy check --riscv64 src/hello.cyr
is "T6 check" "0" "$RC"
cy capacity --riscv64 src/hello.cyr
is "T7 capacity" "0 1" "$RC $(grep -c '^cyrius stats:' "$T/err" || true)"
cy package
r1=$(hex "$P/out/keys" 18 2)
cy package --riscv64
is "T8 package" "3e00 0 f300" "$r1 $RC $(hex "$P/out/keys" 18 2)"

echo "a dep's target:"
for a in a64:aarch64 rv:riscv64 x86:x86_64; do
    mkdir -p "$T/dep/${a%%:*}/dist" "$T/dep/proj"
    echo "fn ${a%%:*}_f(): i64 { return 1; }" > "$T/dep/${a%%:*}/dist/${a%%:*}.cyr"
done
{
    printf '[package]\nname = "tg"\nversion = "0.0.1"\n'
    for a in a64:aarch64 rv:riscv64 x86:x86_64; do
        printf '\n[deps.%s]\npath = "../%s"\ntarget = "%s"\nmodules = ["dist/%s.cyr"]\n' "${a%%:*}" "${a%%:*}" "${a#*:}" "${a%%:*}"
    done
} > "$T/dep/proj/cyrius.cyml"
deps() { # [selector]: rc and what lib/ holds
    rm -rf "$T/dep/proj/lib" "$T/dep/proj/cyrius.lock"
    RC=0; ( cd "$T/dep/proj" && "$CLI" deps "$@" ) > "$T/out" 2> "$T/err" < /dev/null || RC=$?
    GOT="$RC $(ls "$T/dep/proj/lib" 2> /dev/null | tr '\n' ' ' || true)"
}
deps --riscv64; is "D1 --riscv64 takes the riscv64 dep only" "0 rv.cyr " "$GOT"
deps --aarch64; is "D2 --aarch64 the aarch64 one" "0 a64.cyr " "$GOT"
deps; is "D3 no selector the x86_64 one" "0 x86.cyr " "$GOT"

echo "no riscv64 compiler:"
CLI="$T/bare/cyrius"
NOCC="error: compiler not found: $T/bare/cycc_riscv64"
rm -f "$P/none"
cy build --riscv64 src/hello.cyr none
is "M1 build names the file, and writes nothing" "1 1 no" "$RC $(grep -cxF "$NOCC" "$T/err" || true) $([ -e "$P/none" ] && echo yes || echo no)"
cy run --riscv64 src/hello.cyr
is "M2 run" "1 1" "$RC $(grep -cxF "$NOCC" "$T/err" || true)"
cy capacity --riscv64 src/hello.cyr
is "M3 capacity" "1 1" "$RC $(grep -cxF "$NOCC" "$T/err" || true)"
CLI="$T/bin/cyrius"

echo "every other selector:"
two() { # <row> <the two, as the line names them> <selectors...>
    r=$1; w=$2; shift 2
    rm -f "$P/none"
    cy build "$@" src/hello.cyr none
    is "$r $w" "1 1 no" "$RC $(grep -cxF "error: $w select two emit targets; pass one" "$T/err" || true) $([ -e "$P/none" ] && echo yes || echo no)"
}
two X1 '--riscv64 and --aarch64' --riscv64 --aarch64
two X2 '--win and --riscv64' --win --riscv64
two X3 '--riscv64 and --agnos' --riscv64 --agnos
two X4 '--riscv64 and --target=js' --riscv64 --target=js
two X5 '--target=cx and --riscv64' --target=cx --riscv64
two X6 '--riscv64 and --target=x86_64-bare-metal-elf' --riscv64 --target=x86_64-bare-metal-elf
two X7 '--riscv64 and --target=aarch64-bare-metal-elf' --riscv64 --target=aarch64-bare-metal-elf
cy build --target=riscv64-bare-metal-elf src/hello.cyr none
is "X8 there is no riscv64 bare-metal target" "1 1" "$RC $(grep -cxF "error: cyrius build: unknown --target 'riscv64-bare-metal-elf'" "$T/err" || true)"

echo "soak:"
soak() { # <row> <selector>
    cy soak 1 "$2"
    is "$1 soak $2: refused before anything compiles" "1 1 0" \
        "$RC $(grep -cxF "error: soak runs the compiler it builds, on this host, and $2 builds one for another target: run soak without it" "$T/err" || true) $(wc -c < "$T/out" | tr -d ' ')"
}
soak S1 --riscv64
soak S2 --aarch64
soak S3 --target=aarch64-bare-metal-elf
cy soak 1
is "S4 a plain soak starts, and wants this host's compiler source" "1 1" \
    "$RC $(grep -cxF 'error: soak: the compiler source for this target is missing: src/main.cyr' "$T/err" || true)"

echo "no emulator:"
# In a mount namespace of its own the CLI finds in /usr/bin what $T/ub holds.
mkdir -p "$T/ub"
if ! unshare --user --map-root-user --mount sh -c 'mount --bind "$1" /usr/bin' x "$T/ub" 2> "$T/ns.err"; then
    if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) failed"; exit 1; fi
    echo "SKIP: $G: E1 - E5 need a mount namespace, and this system refuses it ($(head -1 "$T/ns.err")); the other $GATE_ROWS rows passed"
    exit 77
fi
hid() { # cy, with $T/ub as /usr/bin
    RC=0
    ( cd "$P" && unshare --user --map-root-user --mount sh -c 'mount --bind "$1" /usr/bin && shift && exec "$@"' x "$T/ub" "$CLI" "$@" ) \
        > "$T/out" 2> "$T/err" < /dev/null || RC=$?
}
noqemu() { grep -cxF "error: --$1 runs the program under qemu-$1, and it is not installed (package qemu-user)" "$T/err" || true; }
hid run --riscv64 src/hello.cyr
is "E1 run --riscv64 names qemu-riscv64 and its package" "127 1" "$RC $(noqemu riscv64)"
hid run --aarch64 src/hello.cyr
is "E2 run --aarch64 names qemu-aarch64" "127 1" "$RC $(noqemu aarch64)"
hid test --riscv64 tests/a.tcyr
is "E3 test names it, and the test fails" "127 1 1" "$RC $(noqemu riscv64) $(grep -c '^  FAIL: tests/a.tcyr' "$T/err" || true)"
hid build --riscv64 src/hello.cyr noqemu
r1=$RC
hid run src/hello.cyr
is "E4 a build, and a run for this host, need none" "0 f300 7" "$r1 $(hex "$P/noqemu" 18 2) $RC"
cp /usr/bin/qemu-riscv64 "$T/ub/qemu-riscv64-static"
hid run --riscv64 src/hello.cyr
is "E5 qemu-riscv64-static is taken when it is the one there" 7 "$RC"

if [ "$GATE_FAILS" -gt 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) failed"; exit 1; fi
echo "PASS: $G: $GATE_ROWS rows"
