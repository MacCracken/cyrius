#!/bin/sh
# cx arc A: the `cyrius build --target=cx` + `cyrius run *.cyx` CLI path, end-to-end.
# The 5 internal cx gates prove src/main_cx.cyr self-hosts, NOT that the installed
# CLI reaches the same emit — so without this gate --target=cx can rot behind a
# green check (the macOS-CI-rot pattern). Builds the cyrius CLI, then:
#   (1) build --target=cx an integer program -> a valid CYX (format version byte
#       = 2 since 6.7.20's a7, the zero tail; 1 until then) that `cyrius run` executes
#       with the correct exit code;
#   (2) a float program hard-errors (the A5 EMIT_FLOAT_LIT footgun guard).
#   (7) 6.7.21: --pie / --bounds / --strict reach cycc_cx as they reach cycc.
#   (8) 6.8.2: with no cxvm installed, `run --target=cx x.cyx` builds it with this host's cycc: cxvm runs here,
#       whatever the selector says. `run --aarch64 x.cyx` had it built by cycc_aarch64: it did not start, and stayed in
#       build/ (that command is refused by name now: cli_target_is_used_or_refused.sh X1).
# mutant: cxvm_cross cbt/build.cyr _ensure_cxvm "var cc = _cc_default();" => "var cc = current_cc();" -> "run --target=cx of a .cyx"
#   (9) 6.8.2: `build --target=cx` compiles what `build` does: an include beside the source, [build] defines / modules,
#       a -D, [embed], the package version and the [deps] includes. cycc_cx got the bare file, so each was missing.
#       A dep's `target = "cx"` is read, and the host's `x86_64` and `linux` ones are not cx's.
# mutant: cx_flags_lost cbt/build.cyr compile "        var cc_argv = _run_argv(cc, _cc_flags(), 0);" => "        var cc_argv = _run_argv(cc, vec_new(), 0);" -> "build --target=cx --strict"
# mutant: cx_bare_source cbt/build.cyr compile "    var actual_source = _materialize_source(source);" => "    var actual_source = source;\n    if (_cx_target == 0) { actual_source = _materialize_source(source); }" -> "(9) build --target=cx"
# mutant: cx_host_deps cbt/deps/leaves.cyr _dep_target_matches "    if (_cx_target == 1) { return streq(t, \"cx\"); }\n" => "" -> "(9) the deps of --target=cx"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: cx_cli: no compiler at $CC"; exit 77; }
[ -f src/main_cx.cyr ] || { echo "SKIP: src/main_cx.cyr missing"; exit 77; }

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: cx_cli: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
# An installed home: the CLI with the compiler under test, its cycc_cx and its cxvm beside it, all four
# of this tree. The verbs run from $T: in the checkout the CLI takes ./build first (find_tools,
# cbt/core.cyr), so there it ran whatever cycc_cx and cxvm build/ held, not the ones $CYCC builds.
mkdir -p "$T/bin"
cp "$CC" "$T/bin/cycc"
"$CC" < cbt/cyrius.cyr > "$T/bin/cyrius" 2>/dev/null || { echo "FAIL: cyrius CLI build"; exit 1; }
"$CC" < src/main_cx.cyr > "$T/bin/cycc_cx" 2>/dev/null || { echo "FAIL: cycc_cx build"; exit 1; }
"$CC" < programs/cxvm.cyr > "$T/bin/cxvm" 2>/dev/null || { echo "FAIL: cxvm build"; exit 1; }
chmod +x "$T/bin/cycc" "$T/bin/cyrius" "$T/bin/cycc_cx" "$T/bin/cxvm"
CYR="$T/bin/cyrius"
CYRIUS_HOME="$T"; export CYRIUS_HOME
cd "$T"

# (1) integer build --target=cx -> versioned .cyx -> run
printf 'fn f(): i64 { return 33; }\nsyscall(60, f());\n' > "$T/i.cyr"
"$CYR" build --target=cx "$T/i.cyr" "$T/i.cyx" >/dev/null 2>&1 || { echo "FAIL: cyrius build --target=cx"; exit 1; }
[ -f "$T/i.cyx" ] || { echo "FAIL: no .cyx produced"; exit 1; }
v=$(od -An -j3 -N1 -tu1 "$T/i.cyx" | tr -d ' ')
[ "$v" = "2" ] || { echo "FAIL: .cyx format version byte = $v (want 2)"; exit 1; }
# NB: `cyrius run` exits with the guest's code (33), which is nonzero — capture it
# via `|| rc=$?` so `set -e` doesn't abort before the assertion (the CI-loop trap).
rc=0
"$CYR" run "$T/i.cyx" >/dev/null 2>&1 || rc=$?
[ "$rc" = "33" ] || { echo "FAIL: cyrius run *.cyx exited $rc (want 33)"; exit 1; }

# (2) cx arc B: f64 ARITHMETIC works. 60.0 / 4.0 - 13.0 = 2.0 -> exit 2.
printf 'fn main(): i64 { var a = 60.0; var b = 4.0; var q = f64_div(a, b); var r = f64_sub(q, 13.0); return f64_to(r); }\nvar e = main();\nsyscall(60, e);\n' > "$T/fa.cyr"
"$CYR" build --target=cx "$T/fa.cyr" "$T/fa.cyx" >/dev/null 2>&1 || { echo "FAIL: f64 arithmetic build --target=cx"; exit 1; }
rc=0; "$CYR" run "$T/fa.cyx" >/dev/null 2>&1 || rc=$?
[ "$rc" = "2" ] || { echo "FAIL: cx f64 arithmetic exit $rc (want 2)"; exit 1; }

# (3) global-var-collision fix (RECFIX/fixup-table): 3 globals must be distinct.
printf 'var a = 100;\nvar b = 7;\nvar c = a - b;\nsyscall(60, c);\n' > "$T/g.cyr"
"$CYR" build --target=cx "$T/g.cyr" "$T/g.cyx" >/dev/null 2>&1 || { echo "FAIL: global-var build"; exit 1; }
rc=0; "$CYR" run "$T/g.cyx" >/dev/null 2>&1 || rc=$?
[ "$rc" = "93" ] || { echo "FAIL: cx global vars collide (exit $rc, want 93)"; exit 1; }

# (4) cx arc B follow-up: f64 COMPARES now WORK in conditionals (the flag-less-EJCC
# truthiness fix). gt(10,4) true -> +1; lt(10,4) false -> +0; gt(10,4)==1 true -> +2 = 3.
printf 'fn main(): i64 { var a = 10.0; var b = 4.0; var r = 0; if (f64_gt(a, b)) { r = r + 1; } if (f64_lt(a, b)) { r = r + 100; } if (f64_gt(a, b) == 1) { r = r + 2; } return r; }\nvar e = main();\nsyscall(60, e);\n' > "$T/fc.cyr"
"$CYR" build --target=cx "$T/fc.cyr" "$T/fc.cyx" >/dev/null 2>&1 || { echo "FAIL: f64 compare build --target=cx"; exit 1; }
rc=0; "$CYR" run "$T/fc.cyx" >/dev/null 2>&1 || rc=$?
[ "$rc" = "3" ] || { echo "FAIL: cx f64 compare in conditionals exit $rc (want 3)"; exit 1; }

# (5) f64_sin needs lib/math.cyr on cx, as everywhere: refused by name without it, and with it sin(1.0) * 100 is 84 (6.8.8; cx refused
# all seven such builtins).
printf 'fn main(): i64 { var x = 1.0; var y = f64_sin(x) * 100.0; return f64_to(y); }\nvar e = main();\nsyscall(60, e);\n' > "$T/ts.cyr"
if "$CYR" build --no-deps --target=cx "$T/ts.cyr" "$T/ts.cyx" >/dev/null 2>"$T/ts.err"; then
    echo "FAIL: f64_sin compiled on cx without lib/math.cyr"; exit 1
fi
grep -qF 'f64_sin on cx requires include "lib/math.cyr" (provides _f64_sin_polyfill)' "$T/ts.err" || { echo "FAIL: wrong error for f64_sin:"; cat "$T/ts.err"; exit 1; }
mkdir -p "$T/sin" && ln -s "$ROOT/lib" "$T/sin/lib"
{ echo 'include "lib/math.cyr"'; cat "$T/ts.cyr"; } > "$T/sin/tsm.cyr"
( cd "$T/sin" && "$CYR" build --no-deps --target=cx tsm.cyr "$T/tsm.cyx" ) >/dev/null 2>"$T/ts.err" || { echo "FAIL: f64_sin with lib/math.cyr does not build for cx:"; cat "$T/ts.err"; exit 1; }
rc=0; "$CYR" run "$T/tsm.cyx" >/dev/null 2>&1 || rc=$?
[ "$rc" = "84" ] || { echo "FAIL: cx sin(1.0) * 100: exit $rc (want 84)"; exit 1; }

# (6) cx arc C: the guest syscall path (0x70) does real I/O — a .cyx that WRITES
# to stdout, and exits with the guest write()'s byte count. Proves the pointer-arg
# fixup + arity-correct dispatch route the guest write to the host (not just a
# halt). Cross-OS hosts run the same class of fixture via cross-os-selfhost.sh.
printf 'fn main(): i64 { var w = syscall(1, 1, "cx-io-ok\\n", 9); return w; }\nvar e = main();\nsyscall(60, e);\n' > "$T/io.cyr"
"$CYR" build --target=cx "$T/io.cyr" "$T/io.cyx" >/dev/null 2>&1 || { echo "FAIL: cx I/O build --target=cx"; exit 1; }
# `cyrius run` exits with the guest's code (9) — capture stdout AND rc in one
# ||-guarded assignment so `set -e` doesn't abort on the nonzero exit (the
# CI-loop trap). Command substitution captures stdout regardless of exit code.
io_rc=0; io_out=$("$CYR" run "$T/io.cyx" 2>/dev/null) || io_rc=$?
[ "$io_out" = "cx-io-ok" ] || { echo "FAIL: cx I/O stdout=[$io_out] (want cx-io-ok)"; exit 1; }
[ "$io_rc" = "9" ] || { echo "FAIL: cx I/O guest write returned $io_rc (want 9 bytes)"; exit 1; }

# (7) 6.7.21: the CLI hands cycc_cx compile()'s flags (cbt/build.cyr: the `_cc_flag_inject`
# environment entries and the `_cc_flags` argv). It passed none of them, each rc 0: `--pie` built a .cyx
# where cycc_cx refuses PIE (6.7.21's a44), `--bounds` compiled with no bounds mode, `--strict` only warned
# of a public fn defined in two files. Anti-vacuous: each source builds without its flag.
printf 'var x = 1;\nsyscall(60, x);\n' > "$T/p.cyr"
rc=0; "$CYR" build --target=cx --pie "$T/p.cyr" "$T/p.cyx" > "$T/p.out" 2>&1 || rc=$?
{ [ "$rc" = 1 ] && [ ! -f "$T/p.cyx" ] && grep -qF 'error: the cx bytecode output and CYRIUS_PIE=1 select two emit targets (PIE names an ELF output, and a .cyx is none); set one' "$T/p.out"; } \
    || { echo "FAIL: build --target=cx --pie: rc $rc, .cyx $([ -f "$T/p.cyx" ] && echo written || echo none) — $(grep -m1 error "$T/p.out") (want cycc_cx's PIE refusal, rc 1, no .cyx)"; exit 1; }
"$CYR" build --target=cx "$T/p.cyr" "$T/p0.cyx" >/dev/null 2>&1 || { echo "FAIL: build --target=cx without --pie (the control)"; exit 1; }
printf '#ifdef CYRIUS_BOUNDS\nvar r = cx_bounds_marker_q;\n#endif\nsyscall(60, 3);\n' > "$T/b.cyr"
rc=0; "$CYR" build --target=cx --bounds "$T/b.cyr" "$T/b.cyx" > "$T/b.out" 2>&1 || rc=$?
{ [ "$rc" = 1 ] && grep -q cx_bounds_marker_q "$T/b.out"; } \
    || { echo "FAIL: build --target=cx --bounds: rc $rc — cycc_cx compiled without the bounds mode (want rc 1 naming the CYRIUS_BOUNDS arm's marker)"; exit 1; }
rc=0; "$CYR" build --target=cx "$T/b.cyr" "$T/b0.cyx" >/dev/null 2>&1 && "$CYR" run "$T/b0.cyx" >/dev/null 2>&1 || rc=$?
[ "$rc" = 3 ] || { echo "FAIL: build --target=cx without --bounds (the control): exit $rc (want the .cyx to run to 3)"; exit 1; }
mkdir -p "$T/st"
printf 'pub fn dupf(): i64 { return 1; }\n' > "$T/st/da.cyr"
printf 'include "da.cyr"\npub fn dupf(): i64 { return 2; }\nsyscall(60, dupf());\n' > "$T/st/d.cyr"
rc=0; ( cd "$T/st" && "$CYR" build --target=cx --strict d.cyr d.cyx ) > "$T/st.out" 2>&1 || rc=$?
{ [ "$rc" = 1 ] && [ ! -f "$T/st/d.cyx" ] && grep -q "duplicate fn 'dupf' is defined in da.cyr and" "$T/st.out"; } \
    || { echo "FAIL: build --target=cx --strict: rc $rc — $(grep -m1 dupf "$T/st.out") (want the --strict refusal naming da.cyr, rc 1, no .cyx)"; exit 1; }
rc=0; ( cd "$T/st" && "$CYR" build --target=cx d.cyr d0.cyx ) > "$T/st0.out" 2>&1 || rc=$?
{ [ "$rc" = 0 ] && grep -q "last definition wins" "$T/st0.out"; } || { echo "FAIL: build --target=cx without --strict (the control): rc $rc"; exit 1; }

# (8) 6.8.2: an install with no cxvm, in a checkout: `cyrius run x.cyx` builds it there first.
mkdir -p "$T/nox/bin" "$T/jit"
cp "$T/bin/cycc" "$T/bin/cyrius" "$T/bin/cycc_cx" "$T/nox/bin/"
ln -s "$ROOT/lib" "$ROOT/src" "$ROOT/programs" "$T/jit/"
rc=0; ( cd "$T/jit" && CYRIUS_HOME="$T/nox" "$T/nox/bin/cyrius" run --target=cx "$T/i.cyx" ) > "$T/jit.out" 2>&1 || rc=$?
m=$(od -An -tx1 -j18 -N2 "$T/jit/build/cxvm" 2>/dev/null | tr -d ' \n') || true
{ [ "$rc" = 33 ] && [ "$m" = "$(od -An -tx1 -j18 -N2 "$T/bin/cxvm" | tr -d ' \n')" ]; } \
    || { echo "FAIL: run --target=cx of a .cyx with no cxvm yet: rc $rc (want 33), a cxvm of e_machine '$m' built (want this host's): $(grep -m1 error "$T/jit.out" || true)"; exit 1; }

# (9) 6.8.2: a project. 1 the include beside the source, 2 [build] defines, 4 [build] modules, 8 [embed], 16 the version,
# 32 a [deps] stdlib include, 64 the -D (which stands in for the manifest's defines, so 2 goes).
P="$T/proj"; mkdir -p "$P/src"
cat > "$P/cyrius.cyml" << 'EOF'
[package]
name = "cxp"
version = "4.5.6"

[build]
entry = "src/m.cyr"
output = "m.out"
defines = ["FROM_MANIFEST"]
modules = ["src/module.cyr"]

[embed]
hello = "src/hello.txt"

[deps]
stdlib = ["string"]
EOF
printf 'hi!' > "$P/src/hello.txt"
printf 'fn beside(): i64 { return 1; }\n' > "$P/src/beside.cyr"
printf 'fn module_fn(): i64 { return 4; }\n' > "$P/src/module.cyr"
cat > "$P/src/m.cyr" << 'EOF'
include "beside.cyr"
var n = beside() + module_fn();
#ifdef FROM_MANIFEST
n = n + 2;
#endif
#ifdef FROM_LINE
n = n + 64;
#endif
if (load8(hello()) == 104) { n = n + 8; }
if (load8(CYRIUS_PKG_VERSION) == 52) { n = n + 16; }
if (strlen("abc") == 3) { n = n + 32; }
syscall(60, n);
EOF
cp -r "$ROOT/lib" "$T/lib"                 # the store that [deps] stdlib is taken from
pcy() { rc=0; ( cd "$P" && CYRIUS_RESOLVED=1 "$CYR" "$@" ) > "$T/p.out" 2>&1 || rc=$?; }
for a in "" "-D FROM_LINE"; do
    want=63; [ -z "$a" ] || want=125
    # shellcheck disable=SC2086
    pcy build $a src/m.cyr m.elf
    rc=0; "$P/m.elf" || rc=$?
    [ "$rc" = "$want" ] || { echo "FAIL: (9) the control: build $a for this host exits $rc (want $want): $(grep -m1 error "$T/p.out" || true)"; exit 1; }
    # shellcheck disable=SC2086
    pcy build --target=cx $a src/m.cyr m.cyx
    rc=0; "$T/bin/cxvm" "$P/m.cyx" || rc=$?
    [ "$rc" = "$want" ] || { echo "FAIL: (9) build --target=cx $a: the program exits $rc (want $want, as for this host): $(grep -m1 error "$T/p.out" || true)"; exit 1; }
done
[ "$(stat -c %a "$P/m.cyx")" = 644 ] || { echo "FAIL: (9) the .cyx has mode $(stat -c %a "$P/m.cyx") (want 644: it is data)"; exit 1; }
for a in cx x86_64 linux; do
    mkdir -p "$T/dep_$a/dist"
    printf '[package]\nname = "dep_%s"\nversion = "1.0.0"\n' "$a" > "$T/dep_$a/cyrius.cyml"
    printf 'fn dep_%s(): i64 { return 1; }\n' "$a" > "$T/dep_$a/dist/dep_$a.cyr"
    printf '\n[deps.dep_%s]\npath = "../dep_%s"\nmodules = ["dist/dep_%s.cyr"]\ntarget = "%s"\n' "$a" "$a" "$a" "$a" >> "$P/cyrius.cyml"
done
deps_of() { rm -f "$P"/lib/dep_*.cyr; pcy deps "$@"; got=$(cd "$P/lib" && ls dep_*.cyr 2> /dev/null | tr '\n' ' ' || true); }
deps_of
[ "$got" = "dep_linux.cyr dep_x86_64.cyr " ] || { echo "FAIL: (9) the control: the deps of this host are [$got] (rc $rc): $(grep -m1 error "$T/p.out" || true)"; exit 1; }
deps_of --target=cx
[ "$got" = "dep_cx.cyr " ] || { echo "FAIL: (9) the deps of --target=cx are [$got] (want dep_cx.cyr; rc $rc): $(grep -m1 error "$T/p.out" || true)"; exit 1; }

echo "PASS: cx --target=cx build/run + versioned .cyx; f64 arithmetic + comparisons work; globals distinct; f64_sin calls lib/math.cyr and is refused without it (6.8.8); guest I/O writes to stdout (cx arc A/B/C); --pie, --bounds and --strict reach cycc_cx (6.7.21); cxvm is built for this host, and --target=cx compiles what the host's build does (6.8.2)"
