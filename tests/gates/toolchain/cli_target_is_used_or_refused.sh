#!/bin/sh
# Gate: the target that is named is the one a verb compiles for and runs, or the verb says by name why not (6.8.2).
#
# WHY. `--target=cx` and `--target=js` were read by `cyrius build` alone. run, test, bench, fuzz, smoke, doctest, check,
# capacity and soak took them, compiled for this host and reported on that: `cyrius run --target=cx a.cyr` ran an x86_64
# program, `cyrius check --target=cx` gave cycc's verdict. run and test did run a --agnos program and a bare-metal
# image, on Linux; capacity measured a compile for this host whatever was named. The user, 2026-12-23: "making it work correctly for the target
# named or fail is the target is miss named".
#
# HOW. A bin/ of this tree's CLI, cycc, cycc_aarch64, cycc_riscv64, cycc_cx and cxvm, built by $CYCC (default
# build/cycc), a throwaway home and a private wine prefix. The harnesses pass on one target only, the one a -D names.
#
#   A  every verb that takes a target (`_cli_verb_compiles`, and deps) over every row of the CLI's own table (`_tgt_row`,
#      cbt/cli_args.cyr), against the answer written down here: it runs there, it is made, or it is refused by name. A
#      verb or a selector this gate does not know is a FAIL: a new one says here what it does.
#   R  the four commands of the report, verbatim: 5 from cxvm (named as missing when it is away), js and bare metal
#      refused with the build line, test 0, check with cycc_cx's verdict
#   T  test --target=cx: a file that passes, one that fails, a directory of both, a summary that says FAIL under exit 0,
#      a deadline; run: arguments, stdin, the exit code; bench and fuzz: the report line
#   M  no cycc_cx, no cxvm: one named line, rc 1, before anything runs; a dry run asks for neither
#   N  a name that is no target: every name there is, and the option that is meant when it is another word for one
#   X  a .cyx with another target; fuzz --poison with cx; self and pulsar, which take no target
#   C  capacity reads the tables of the named target's compile; check --target=js asks the TypeScript front end
#   G  the guide's table of verbs has every verb that takes a target
#   D  distlib and publish --target=cx check the bundle with cycc_cx: a fn the consumer supplies is no defect there, as
#      it is none for any other target; a construct cx refuses is, and so is a name the stdlib retired
#   W  (wine) cyrius.exe: run and test under cx, js refused; `build` and `check` share js's refusal, which names no verb
#
# The box needs qemu-user and wine for the rows of those programs. Without one its rows are the named refusal, which is
# asserted too, and the PASS line says which. CHANGELOG [6.8.2]
# mutant: cx_ignored cbt/cli_args.cyr _cli_apply_target "_cx_target = reads;" => "_cx_target = 0;" -> "R1"
# mutant: host_cc cbt/core.cyr current_cc "    if (_cx_target == 1) { return _cc_cx; }\n" => "" -> "R1"
# mutant: unrefused cbt/cli_args.cyr _cli_apply_target "    if (_cli_target_refused(verb) != 0) { return 1; }\n" => "" -> "R2"
# mutant: agnos_on_linux cbt/cli_args.cyr _tgt_row "--agnos|-|" => "--agnos|os|" -> "A run --agnos"
# mutant: verb_forgotten cbt/cli_args.cyr _cli_verb_use " || streq(verb, \"smoke\") == 1" => "" -> "A smoke --target=cx"
# mutant: row_added cbt/cli_args.cyr _tgt_row "    return 0;\n" => "    if (i == 10) { return \"--target=new|-|new|<source> <output>\"; }\n    return 0;\n" -> "A --target=new"
# mutant: no_list cbt/cli_args.cyr _cli_fail_target "    _tgt_list();\n" => "" -> "N1"
# mutant: no_hint cbt/cli_args.cyr _cli_fail_target "{ _tgt_hint(tok); }" => "{ }" -> "N2"
# mutant: capacity_of_host cbt/commands/capacity.cyr cmd_capacity "        var strip = _cc_child_inject(inj);\n" => "        var strip = 0;\n" -> "C1"
# mutant: js_as_cyrius cbt/commands/check.cyr cmd_check "if (_js_target == 1) { r = _emit_js(actual, ck_out); }" => "if (_js_target == 7) { r = _emit_js(actual, ck_out); }" -> "C2"
# mutant: cyx_any_target cbt/commands/build_run.cyr cmd_run "        if (_cli_cyx_refuses_target(source) == 1) { return 1; }\n" => "" -> "X1"
# mutant: js_refusal_names_build cbt/build.cyr _win_emit_js_refuse "_err(\"--target=js is" => "_err(\"build --target=js is" -> "W4"
# mutant: win_capture cbt/build.cyr _win_run_timed "wbuf = _win_cmdline_cap(path, wcap, by);" => "wbuf = _win_cmdline_cap(path, wcap, 0);" -> "W2"
# mutant: cx_undef_is_a_defect cbt/commands/distlib/distlib.cyr _distlib_selfcheck "            if (check_r != 0 && _cx_target == 1) { check_r = _distlib_cx_undef_only(dl_errf); }\n" => "" -> "D1"
# mutant: cx_any_error_passes cbt/commands/distlib/distlib.cyr _distlib_cx_undef_only "if (_distlib_cx_undef_line(b + p, e - p) == 0) { return 1; }" => "" -> "D2 the same construct alone"
# mutant: cx_expected_line_said cbt/commands/distlib/unit.cyr _distlib_show_errors "if (hit == 1 && _distlib_cx_undef_line(buf + p, e - p) == 0) {" => "if (hit == 1) {" -> "D2"
# mutant: guide_misses_a_verb docs/guides/cyrius-guide.md - "| `package` | takes" => "| | takes" -> "G "
# mutant: late_tools cbt/cyrius.cyr main "        if (_cx_tools(cmd) != 0) { return 1; }\n" => "" -> "M3"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
G=cli_target_is_used_or_refused
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp"; exit 1; }
WP="$T/wine"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
ulimit -c 0 2> /dev/null || true
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DEFINES CYRIUS_DCE CYRIUS_PIE CYRIUS_LOCAL CYRIUS_LOCKED 2> /dev/null || true
export HOME="$T/home" CYRIUS_HOME="$T/home/.cyrius" CYRIUS_RESOLVED=1 CYRIUS_TEST_TIMEOUT=60
export WINEPREFIX="$WP" XDG_CACHE_HOME="$T/home/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'

mkdir -p "$T/bin" "$T/cc" "$T/home" "$T/p/tests/smcyr" "$T/p/dir" "$T/none"
cp "$CC" "$T/bin/cycc"
# driver-names: the compilers an x86_64 Linux CLI has for another target
for d in main_aarch64:cycc_aarch64 main_riscv64:cycc_riscv64 main_cx:cycc_cx; do
    drv_cc "${d%%:*}" "$T/cc" || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
    cp "$T/cc/${d%%:*}" "$T/bin/${d##*:}"
done
for f in programs/cxvm.cyr:cxvm cbt/cyrius.cyr:cyrius; do
    ( cd "$ROOT" && "$CC" < "${f%%:*}" > "$T/bin/${f##*:}" 2> "$T/b.err" ) && [ -s "$T/bin/${f##*:}" ] \
        || { echo "FAIL: $G: ${f%%:*} does not build: $(grep -m1 error "$T/b.err" || true)"; exit 1; }
    chmod +x "$T/bin/${f##*:}"
done

P="$T/p"
# exit code by target: 20 x86_64 Linux, 21 cx, 22 aarch64 Linux, 23 riscv64 Linux, 24 Windows, 25 agnos; with
# -D WANT_<n> it is 0 where that is the target and 1 elsewhere
cat > "$P/w.body" << 'EOF'
var t = 20;
#ifdef CYRIUS_TARGET_CX
t = 21;
#endif
#ifdef CYRIUS_TARGET_LINUX
#ifdef CYRIUS_ARCH_AARCH64
t = 22;
#endif
#ifdef CYRIUS_ARCH_RISCV64
t = 23;
#endif
#endif
#ifdef CYRIUS_TARGET_WIN
t = 24;
#endif
#ifdef CYRIUS_TARGET_AGNOS
t = 25;
#endif
var want = 0;
#ifdef WANT_21
want = 21;
#endif
#ifdef WANT_22
want = 22;
#endif
#ifdef WANT_23
want = 23;
#endif
#ifdef WANT_24
want = 24;
#endif
if (want != 0) { t = t != want; }
syscall(60, t);
EOF
for f in w.cyr w.bcyr w.fcyr tests/w.tcyr tests/smcyr/w.smcyr; do cp "$P/w.body" "$P/$f"; done
{ sed 's/^/# >>> /' "$P/w.body"; echo '# === 0'; echo 'fn documented(): i64 { return 0; }'; } > "$P/doc.cyr"
printf 'syscall(60, 5);\n' > "$P/a.cyr"
printf 'syscall(60, 0);\n' > "$P/t.tcyr"

CLI="$T/bin/cyrius"
# cy <args...>: the CLI in the project; stdout in $T/out, stderr in $T/err, the exit code in RC
cy() { RC=0; ( cd "$P" && timeout 300 "$CLI" "$@" ) > "$T/out" 2> "$T/err" < /dev/null || RC=$?; }
said() { sed 's/^/      /' "$T/out" "$T/err" | head -6; }
is() { # <row> <want> <got>
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted [$2], got [$3]"; said; fi
}
errs() { grep -cxF "$1" "$T/err" || true; }

echo "A: every verb over every target:"
sed -n '/^fn _tgt_row(/,/^}/s/^    if (i == [0-9]*) { return "\([^|]*\)|\([^|]*\)|[^|]*|\([^"]*\)"; }$/\1|\2|\3/p' "$ROOT/cbt/cli_args.cyr" > "$T/rows"
nrow=$(sed -n '/^fn _tgt_row(/,/^}/p' "$ROOT/cbt/cli_args.cyr" | grep -c 'return "' || true)
sed -n '/^fn _cli_verb_compiles(/,/^}/s/.*streq(verb, "\([a-z-]*\)").*/\1/p' "$ROOT/cbt/cli_args.cyr" > "$T/verbs"
echo deps >> "$T/verbs"
is "A the table is read whole" "$nrow" "$(wc -l < "$T/rows" | tr -d ' ')"
[ "$nrow" -ge 10 ] && [ "$(wc -l < "$T/verbs")" -ge 15 ] || bad "A: read $nrow targets and $(wc -l < "$T/verbs") verbs"
# does this system start a PE (a binfmt_misc entry for wine)? Asked of one: /proc may not show the entry
CYRIUS_TARGET_WIN=1 "$CC" < "$P/a.cyr" > "$T/a.exe" 2> /dev/null && chmod +x "$T/a.exe" || true
rc=0; timeout 120 "$T/a.exe" > /dev/null 2>&1 < /dev/null || rc=$?
PE=no; [ "$rc" != 5 ] || PE=yes
LEFT=""
# tgt <selector>: what it must run as, W (a -D value) and MISS, the line of a box that cannot start it
tgt() {
    MISS=""
    case $1 in
        --aarch64) W=22; [ -x /usr/bin/qemu-aarch64 ] || [ -x /usr/bin/qemu-aarch64-static ] || MISS="error: --aarch64 runs the program under qemu-aarch64, and it is not installed (package qemu-user)" ;;
        --riscv64) W=23; [ -x /usr/bin/qemu-riscv64 ] || [ -x /usr/bin/qemu-riscv64-static ] || MISS="error: --riscv64 runs the program under qemu-riscv64, and it is not installed (package qemu-user)" ;;
        --win) W=24; [ "$PE" = yes ] || MISS="error: could not start " ;;
        --target=cx) W=21 ;;
        --agnos|--target=js|--target=x86_64-bare-metal-elf|--target=aarch64-bare-metal-elf) W="" ;;
        --target=riscv64-bare-metal-elf|--target=riscv64-bare-metal-bin) W="" ;;
        *) bad "A $1: this gate does not know the target: say what each verb does with it"; return 1 ;;
    esac
}
while IFS='|' read -r sel runs ops <&3; do
    tgt "$sel" || continue
    row="A"; good=0
    while read -r v <&4; do
        case $v in
            build) f="w.cyr o_$v" ;; run|check|capacity) f=w.cyr ;; test) f=tests/w.tcyr ;; bench) f=w.bcyr ;; fuzz) f=w.fcyr ;;
            doctest) f=doc.cyr ;; soak) f=1 ;; smoke|audit|package|distlib|publish|deps) f="" ;;
            *) bad "A $v: this gate does not know the verb: say what it does with a target"; continue ;;
        esac
        d=""; [ -z "$W" ] || d="-D WANT_$W"
        [ "$v" != deps ] || d=""
        # shellcheck disable=SC2086
        cy $v $sel $d $f
        none="error: $v: cyrius has nothing that runs what $sel builds. To build it: cyrius build $sel $ops"
        nojs="error: $v works on cyrius source, and --target=js turns TypeScript into JavaScript: cyrius build $sel $ops"
        want=""; got=$RC
        case $v in
            run|test|bench|fuzz|smoke|doctest|audit)
                if [ "$runs" = - ]; then want="1 1"; got="$RC $(errs "$none")"
                elif [ -n "$MISS" ]; then want=named; LEFT="$LEFT $sel"
                    if [ "$RC" != 0 ] && grep -qF "$MISS" "$T/err"; then got=named; fi
                else want=0; fi ;;
            soak) want="1 1"; got="$RC $(errs "error: soak runs what it builds, on this host, and $sel builds for another target: run soak without it")" ;;
            capacity|distlib|publish|deps)
                if [ "$sel" = --target=js ]; then want="1 1"; got="$RC $(errs "$nojs")"
                else want=taken; got=taken; ! grep -qE "nothing that runs|another target|unknown" "$T/err" || got=refused; fi ;;
            build) [ "$sel" = --target=js ] || want=0; [ -n "$want" ] || { want=1; [ "$RC" != 0 ] || want=0; } ;;
            check) want=0; [ "$sel" != --target=js ] || want=1 ;;     # w.cyr is no TypeScript: the front end says so
            package) want=ark; got=ark ;;                              # not this gate's: `cyrius package` is ark's
        esac
        if [ "$want" = "$got" ]; then good=$((good + 1)); else bad "$row $v $sel: wanted [$want], got [$got]"; said; fi
    done 4< "$T/verbs"
    [ "$good" -lt 15 ] || ok "A $sel: $good verbs"
done 3< "$T/rows"
rm -f "$P"/o_build

echo "R: the report's own commands:"
cy run --target=cx a.cyr
is "R1 run --target=cx a.cyr" 5 "$RC"
cy run --target=cx w.cyr
is "R1 what ran is a cx program" 21 "$RC"
cy run --target=js a.cyr
is "R2 run --target=js a.cyr" "1 1" "$RC $(errs "error: run: cyrius has nothing that runs what --target=js builds. To build it: cyrius build --target=js <file.ts> <out.js>")"
cy run --target=x86_64-bare-metal-elf a.cyr
is "R3 run --target=x86_64-bare-metal-elf a.cyr" "1 1" "$RC $(errs "error: run: cyrius has nothing that runs what --target=x86_64-bare-metal-elf builds. To build it: cyrius build --target=x86_64-bare-metal-elf <source> <output>")"
cy test --target=cx t.tcyr
is "R4 test --target=cx t.tcyr" 0 "$RC"
cy check --target=cx a.cyr
is "R5 check --target=cx a.cyr" "0 ok: a.cyr" "$RC $(cat "$T/out")"
ln -s "$ROOT/lib" "$P/lib"
printf 'var y = f64_exp(1.0);\nsyscall(60, 0);\n' > "$P/exp.cyr"   # an instruction on x86_64, a library's fn on cx
cy check exp.cyr
c0=$RC
cy check --target=cx exp.cyr
is "R5 the verdict is cycc_cx's" "0 1 1" "$c0 $RC $(grep -c 'f64_exp on cx requires include' "$T/err" || true)"

echo "T: the verbs under cx:"
cat > "$P/dir/pass.tcyr" << 'EOF'
include "lib/assert.cyr"
var cx = 0;
#ifdef CYRIUS_TARGET_CX
cx = 1;
#endif
assert_eq(cx, 1, "a cx program");
var r = assert_summary();
syscall(60, r);
EOF
sed 's/assert_eq(cx, 1/assert_eq(cx, 0/' "$P/dir/pass.tcyr" > "$P/dir/fail.tcyr"
sed 's/^syscall(60, r);/syscall(60, 0);/' "$P/dir/fail.tcyr" > "$P/lies.tcyr"
printf 'var i = 0;\nwhile (i == 0) { i = 0; }\n' > "$P/spin.tcyr"
cy test --target=cx dir/pass.tcyr
is "T1 a file that passes" "0 1" "$RC $(grep -c '^1 passed, 0 failed' "$T/out" || true)"
cy test --target=cx dir/fail.tcyr
is "T2 a file that fails" "1 1 1" "$RC $(grep -c '^0 passed, 1 failed' "$T/out" || true) $(errs '  FAIL: dir/fail.tcyr (exit 1)')"
cy test --target=cx dir
is "T3 a directory of both" "1 1 1" "$RC $(errs '  FAIL: dir/fail.tcyr (exit 1)') $(grep -c '^1 passed, 1 failed' "$T/out" || true)"
cy test --target=cx lies.tcyr
is "T4 an exit 0 over a failed summary" "1 1" "$RC $(grep -c 'lies.tcyr (exit 0, but the assert summary reports failures)' "$T/err" || true)"
cy test --target=cx --timeout 1 spin.tcyr
is "T5 the deadline ends cxvm" 1 "$(grep -c 'spin.tcyr (timed out after 1s' "$T/err" || true)"
cat > "$P/io.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/args.cyr"
args_init();
var i = 1;
while (argv(i) != 0) { sys_write(1, argv(i), strlen(argv(i))); sys_write(1, ";", 1); i = i + 1; }
var b[64];
var n = sys_read(0, &b, 64);
if (n > 0) { sys_write(1, &b, n); }
sys_exit(argc() + 40);
EOF
RC=0; ( cd "$P" && printf typed | "$CLI" run --target=cx io.cyr one "two words" --three ) > "$T/out" 2> "$T/err" || RC=$?
is "T6 run: arguments, stdin and the exit code" "44 one;two words;--three;typed" "$RC $(cat "$T/out")"
cy fuzz --target=cx -D WANT_21 w.fcyr
is "T7 fuzz: the row" "0 1" "$RC $(grep -c '^  w.fcyr  *PASS$' "$T/out" || true)"
cy bench --target=cx -D WANT_21 w.bcyr
is "T7 bench: the summary" "0 1" "$RC $(grep -c '^=== 1 passed, 0 failed ===$' "$T/out" || true)"

echo "M: a missing half:"
mkdir -p "$T/nocc" "$T/novm"
cp "$T/bin/cycc" "$T/bin/cyrius" "$T/bin/cxvm" "$T/nocc/"
cp "$T/bin/cycc" "$T/bin/cyrius" "$T/bin/cycc_cx" "$T/novm/"
CLI="$T/nocc/cyrius"
cy run --target=cx a.cyr
is "M1 no cycc_cx" "1 1" "$RC $(errs "error: --target=cx needs cycc_cx, which is not beside this cyrius (and there is no src/main_cx.cyr here to build it from)")"
CLI="$T/novm/cyrius"
cy run --target=cx a.cyr
is "M2 no cxvm, so it is what ran R1" "1 1" "$RC $(errs "error: cx bytecode runs in cxvm, which is not beside this cyrius (and there is no programs/cxvm.cyr here to build it from)")"
cy test --target=cx dir
is "M3 no cxvm: said once, and no test was started" "1 1 0" "$RC $(grep -c 'cxvm' "$T/err" || true) $(grep -c 'FAIL' "$T/err" || true)"
cy check --target=cx a.cyr
is "M4 check needs no cxvm" 0 "$RC"
cy test --target=cx --dry-run dir/pass.tcyr
is "M5 a dry run needs neither" "0 dry-run: compile + run dir/pass.tcyr" "$RC $(cat "$T/out")"
CLI="$T/bin/cyrius"

echo "N: a name that is no target:"
ALL=$(sed 's/|.*//' "$T/rows" | awk 'NR > 1 { printf "%s%s", s, p; s = ", " } { p = $0 } END { printf " and %s\n", p }' | sed 's/^/  the targets are /')
n=0
for v in build run test check bench fuzz smoke capacity; do
    for name in cxx riscv ""; do
        cy $v "--target=$name" a.cyr
        if [ "$RC $(errs "error: cyrius $v: unknown --target '$name'") $(errs "$ALL") $(grep -c 'for that target' "$T/err" || true)" = "1 1 1 0" ]; then n=$((n + 1))
        else bad "N1 $v --target=$name: rc $RC"; said; fi
    done
done
is "N1 every name there is is listed, on each verb" 24 "$n"
n=0
for p in aarch64:--aarch64 arm64:--aarch64 riscv64:--riscv64 win:--win Windows:--win agnos:--agnos CX:--target=cx JS:--target=js x86_64-bare-metal:--target=x86_64-bare-metal-elf \
    riscv64-bare-metal:--target=riscv64-bare-metal-elf riscv64-bare-metal-flat:--target=riscv64-bare-metal-bin; do
    cy run "--target=${p%%:*}" a.cyr
    if [ "$RC $(errs "  for that target pass ${p##*:}") $(errs "$ALL")" = "1 1 1" ]; then n=$((n + 1)); else bad "N2 --target=${p%%:*}: rc $RC"; said; fi
done
is "N2 another word for a target is told the option" 11 "$n"
cy test --target
is "N3 --target with no name" "1 1 1" "$RC $(errs "error: cyrius test: option needs a value '--target'") $(errs "$ALL")"
cy run --cx a.cyr
is "N4 --cx is told --target=cx" "1 1 1" "$RC $(errs "error: cyrius run: unknown option '--cx'") $(errs "  for that target pass --target=cx")"
for o in --riscv --arch64; do
    cy build $o a.cyr o
    is "N5 $o" "1 1" "$RC $(errs "error: cyrius build: unknown option '$o'")"
done
cy lint --target=cx a.cyr
is "N6 lint takes no target" "1 1" "$RC $(errs "error: cyrius lint: unknown option '--target=cx'")"

echo "X: what a target does not go with:"
cy build --target=cx a.cyr a.cyx
cy run --aarch64 a.cyx
is "X1 a .cyx is no aarch64 program" "1 1" "$RC $(errs "error: run: a.cyx is cx bytecode, and --aarch64 names another target: run it without that")"
cy run --target=cx a.cyx
is "X2 a .cyx with --target=cx" 5 "$RC"
cy fuzz --poison --target=cx w.fcyr
is "X3 fuzz --poison with cx" "1 1" "$RC $(errs "error: fuzz: --poison has no redzones in a cx program (lib/poison.cyr): run fuzz without it, or for this host")"
for v in self pulsar; do
    cy $v --target=cx
    is "X4 $v takes no target" "1 1" "$RC $(errs "error: cyrius $v: unknown option '--target=cx'")"
done
cy audit --internal --target=cx
is "X5 audit --internal is about this host" "1 1" "$RC $(errs "error: audit --internal builds and runs for this host, and --target=cx names another target: run it without that")"

echo "C: the tables and the front end of the named target:"
stats() { grep -E 'code_size|identifiers' "$1" | tr -s ' ' | tr '\n' ' '; }
for p in "|cycc|" "--target=cx|cycc_cx|" "--aarch64|cycc_aarch64|" "--win|cycc|CYRIUS_TARGET_WIN=1" "--agnos|cycc|CYRIUS_TARGET_AGNOS=1" "--target=x86_64-bare-metal-elf|cycc|CYRIUS_KERNEL=1 CYRIUS_ELF64_KERNEL=1" \
    "--target=riscv64-bare-metal-elf|cycc_riscv64|CYRIUS_KERNEL=1"; do
    sel=${p%%|*}; rest=${p#*|}; envs=${rest#*|}
    # shellcheck disable=SC2086
    env CYRIUS_STATS=1 $envs "$T/bin/${rest%%|*}" < "$P/a.cyr" > /dev/null 2> "$T/s.err" || true
    # shellcheck disable=SC2086
    cy capacity $sel a.cyr
    is "C1 capacity $sel" "0 $(stats "$T/s.err")" "$RC $(stats "$T/err")"
done
printf 'const x: number = 7;\nconsole.log(x);\n' > "$P/g.ts"
printf 'const x: = = 7;\n' > "$P/b.ts"
cy check --target=js g.ts
is "C2 check --target=js of TypeScript" "0 ok: g.ts" "$RC $(cat "$T/out")"
cy check --target=js b.ts
is "C2 and of a file that is none" "1 1" "$RC $(errs "error: b.ts (compiler exit 1)")"
is "C2 no refusal of the compile that build and check share names one of them" 0 "$(grep -cE '_err(_ctx)?\("(build|check) --target=js' "$ROOT/cbt/build.cyr" || true)"

echo "G: the guide:"
sed -n '/^| verb | with a target |$/,/^$/p' "$ROOT/docs/guides/cyrius-guide.md" | sed 's/^| \([^|]*\) |.*/ \1 /' > "$T/guide"
missing=""
while read -r v; do grep -qF "\`$v\`" "$T/guide" || missing="$missing $v"; done < "$T/verbs"
is "G every verb that takes a target is in the guide's table" "" "$missing"

echo "D: a bundle checked for cx:"
mkdir -p "$T/d/src" "$CYRIUS_HOME"
cp -r "$ROOT/lib" "$CYRIUS_HOME/lib"
printf '[package]\nname = "dl"\nversion = "0.1.0"\n\n[lib]\nmodules = ["src/a.cyr"]\n\n[deps]\nstdlib = ["string", "math"]\n' > "$T/d/cyrius.cyml"
# dl <the body of src/a.cyr> <verb...>: the CLI in that project; publish finds no repository to tag
dl() {
    printf "$1" > "$T/d/src/a.cyr"; shift; rm -rf "$T/d/dist"
    RC=0; ( cd "$T/d" && GIT_DIR="$T/none.git" timeout 300 "$CLI" "$@" ) > "$T/out" 2> "$T/err" < /dev/null || RC=$?
}
HOOK='fn dl_f(): i64 { return consumer_hook(1); }\n'
for v in distlib publish; do
    dl "$HOOK" $v
    c0=$RC
    dl "$HOOK" $v --target=cx
    is "D1 $v: a fn the consumer supplies" "0 0 1 0 1" "$c0 $RC $(errs '  consumer_hook (every target)') $(grep -c 'error' "$T/err" || true) $(grep -c '^fn dl_f' "$T/d/dist/dl.cyr" || true)"
done
ASM='fn dl_g(x): i64 { asm { nop; } return x; }\n'
dl "$HOOK$ASM" distlib
c0=$RC
dl "$HOOK$ASM" distlib --target=cx
is "D2 a construct cx refuses, beside such a fn: it alone is named" "0 1 1 2" "$c0 $RC $(grep -c 'inline asm not supported in cyrius-x' "$T/err" || true) $(grep -c 'error' "$T/err" || true)"
dl "$ASM" distlib --target=cx
is "D2 the same construct alone" "1 1 2" "$RC $(grep -c 'inline asm not supported in cyrius-x' "$T/err" || true) $(grep -c 'error' "$T/err" || true)"
dl 'fn dl_g(x): f64 { return f64_exp(x); }\n' distlib --target=cx
is "D2 f64_exp, which needs lib/math.cyr on cx: the leaf is found (6.8.8)" "0 0 1" "$RC $(grep -c 'error' "$T/err" || true) $(grep -c '^math' "$T/d/dist/dl.deps" || true)"
dl 'fn dl_f(): i64 { return payload(1); }\n' distlib --target=cx
is "D3 a name the stdlib retired" "1 1" "$RC $(errs 'error: distlib: the bundle calls a RETIRED stdlib name: dist/dl.cyr')"

if command -v wine > /dev/null 2>&1; then
    echo "W: cyrius.exe:"
    mkdir -p "$T/win"
    # driver-names: the cx compiler as a Windows program; cycc.exe is not run
    for f in src/main_cx.cyr:cycc_cx programs/cxvm.cyr:cxvm cbt/cyrius.cyr:cyrius; do
        ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "${f%%:*}" > "$T/win/${f##*:}.exe" 2> "$T/b.err" ) && [ -s "$T/win/${f##*:}.exe" ] \
            || bad "W: ${f%%:*} does not build for Windows: $(grep -m1 error "$T/b.err" || true)"
    done
    cp "$T/a.exe" "$T/win/cycc.exe"
    wcy() { RC=0; ( cd "$P" && timeout 300 wine "$T/win/cyrius.exe" "$@" ) > "$T/out" 2> "$T/err" < /dev/null || RC=$?; tr -d '\r' < "$T/err" > "$T/e1"; mv "$T/e1" "$T/err"; }
    wcy run --target=cx w.cyr a b
    is "W1 run --target=cx" 21 "$RC"
    wcy test --target=cx dir
    is "W2 test --target=cx, a directory: the output is captured, and graded" "1 1 1" "$RC $(grep -c '^1 passed, 1 failed' "$T/out" || true) $(grep -c 'FAIL: dir.fail.tcyr (exit 1)' "$T/err" || true)"
    wcy run --target=js a.cyr
    is "W3 run --target=js" "1 1" "$RC $(errs "error: run: cyrius has nothing that runs what --target=js builds. To build it: cyrius build --target=js <file.ts> <out.js>")"
    for v in "build --target=js g.ts g.js" "check --target=js g.ts"; do
        # shellcheck disable=SC2086
        wcy $v
        is "W4 $v" "1 1" "$RC $(errs "error: --target=js is not available on this target")"
    done
else
    LEFT="$LEFT cyrius.exe"
fi

[ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G: $GATE_FAILS of $((GATE_FAILS + GATE_ROWS)) rows failed"; exit 1; }
[ "$GATE_ROWS" -ge 50 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran"; exit 1; }
# shellcheck disable=SC2086
[ -z "$LEFT" ] || LEFT="; this box starts no program of: $(printf '%s\n' $LEFT | LC_ALL=C sort -u | tr '\n' ' ')(each named, by the CLI)"
echo "PASS: $G: $GATE_ROWS rows$LEFT"
