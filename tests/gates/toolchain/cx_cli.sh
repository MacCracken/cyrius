#!/bin/sh
# cx arc A: the `cyrius build --target=cx` + `cyrius run *.cyx` CLI path, end-to-end.
# The 5 internal cx gates prove src/main_cx.cyr self-hosts, NOT that the installed
# CLI reaches the same emit — so without this gate --target=cx can rot behind a
# green check (the macOS-CI-rot pattern). Builds the cyrius CLI, then:
#   (1) build --target=cx an integer program -> a valid CYX (format version byte
#       = 2 since 6.7.20's a7, the zero tail; 1 until then) that `cyrius run` executes
#       with the correct exit code;
#   (2) a float program hard-errors (the A5 EMIT_FLOAT_LIT footgun guard).
#   (7) 6.7.21: --pie / --bounds / --strict reach cycc_cx as they reach cycc (`_emit_cx`); mutation: its
#       POSIX child back to `_envp` and [cc, NUL] -> RED at the --pie row (a 104 B .cyx, rc 0).
#   (8) 6.8.2: with no cxvm installed, `run --aarch64 x.cyx` builds it with this host's cycc: cxvm runs here,
#       whatever the selector says. It was built by cycc_aarch64, did not start, and stayed in build/.
# mutant: cxvm_cross cbt/build.cyr _ensure_cxvm "var cc = _cc_default();" => "var cc = current_cc();" -> "run --aarch64 of a .cyx"
# Re-run by programs/dev/mutate.cyr (6.7.22): (7)'s mutation.
# mutant: cx_flags_lost cbt/build.cyr _emit_cx "sys_execve(cc, _run_argv(cc, _cc_flags(), 0), _cc_child_envp(inj, 0));" => "sys_execve(cc, _run_argv(cc, vec_new(), 0), _envp);" -> "build --target=cx --pie"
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

# (5) transcendentals still fail loud (f64_sin — no libm opcodes yet).
printf 'fn main(): i64 { var x = 1.0; var y = f64_sin(x); return 0; }\nvar e = main();\nsyscall(60, e);\n' > "$T/ts.cyr"
if "$CYR" build --target=cx "$T/ts.cyr" "$T/ts.cyx" >/dev/null 2>"$T/ts.err"; then
    echo "FAIL: f64_sin compiled on cx — transcendentals must fail loud"; exit 1
fi
grep -q "not yet supported on the cx bytecode target" "$T/ts.err" || { echo "FAIL: wrong transcendental error:"; cat "$T/ts.err"; exit 1; }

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

# (7) 6.7.21: the CLI hands cycc_cx compile()'s flags (`_emit_cx`, cbt/build.cyr: the `_cc_flag_inject`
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
cp "$T/bin/cycc" "$T/bin/cyrius" "$T/nox/bin/"
( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$T/nox/bin/cycc_aarch64" 2>/dev/null ) && chmod +x "$T/nox/bin/cycc_aarch64" \
    || { echo "FAIL: cycc_aarch64 build"; exit 1; }
ln -s "$ROOT/lib" "$ROOT/src" "$ROOT/programs" "$T/jit/"
rc=0; ( cd "$T/jit" && CYRIUS_HOME="$T/nox" "$T/nox/bin/cyrius" run --aarch64 "$T/i.cyx" ) > "$T/jit.out" 2>&1 || rc=$?
m=$(od -An -tx1 -j18 -N2 "$T/jit/build/cxvm" 2>/dev/null | tr -d ' \n') || true
{ [ "$rc" = 33 ] && [ "$m" = "$(od -An -tx1 -j18 -N2 "$T/bin/cxvm" | tr -d ' \n')" ]; } \
    || { echo "FAIL: run --aarch64 of a .cyx with no cxvm yet: rc $rc (want 33), a cxvm of e_machine '$m' built (want this host's): $(grep -m1 error "$T/jit.out" || true)"; exit 1; }

echo "PASS: cx --target=cx build/run + versioned .cyx; f64 arithmetic + comparisons work; globals distinct; transcendentals fail loud; guest I/O writes to stdout (cx arc A/B/C); --pie, --bounds and --strict reach cycc_cx (6.7.21); cxvm is built for this host (6.8.2)"
