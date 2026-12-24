#!/bin/sh
# Gate: a cx guest has a command line and a stdin of its own (6.8.2).
#
# WHY. Through 6.8.1 cxvm read the program from its standard input and nothing else: a guest's argc() was always 0, what
# it read from fd 0 was the end of its own .cyx, and `cyrius run p.cyx a` was refused. `cyrius run --target=cx p.cyr a`
# could then only drop its arguments and its input, where `--riscv64` hands both to qemu.
#
# HOW. cxvm, cycc_cx and the CLI of this tree, built by $CYCC (default build/cycc). One guest prints its arguments, each
# after a `;`, then what it reads from fd 0, and exits with argc().
#
#   V1  `cxvm p.cyx one "two words" ""`: the arguments whole, argv(0) the path as given, stdin the caller's
#   V2  `cxvm < p.cyx`: no arguments, stdin at end of file
#   V3  fd 0 closed: the guest's fd 0 is closed too (-9), though cxvm opened the .cyx on that number
#   V4  a file that is not there, and a word that starts with `-`: named, exit 1
#   V5  arguments that do not fit beside the image: refused by name, exit 1; the same program with none runs
#   V6  the guest's heap starts past its arguments: 1 MB allocated, zeroed and reset leaves them as they were
#   R1  `cyrius run p.cyx one "two words" --three`: the same guest, stdin the caller's
#   R2  a .cyx whose name starts with `-`, after `--`
#   W1  (wine) V1 on cxvm.exe, W2 R1 on cyrius.exe. A named SKIP without wine: every cross-OS leg runs V1's shape on its host
# CHANGELOG [6.8.2]
# mutant: args_not_placed programs/cxvm.cyr - "    ci = ci + 1;\n}\n_cx_args_place();\n" => "    ci = ci + 1;\n}\n" -> "V1"
# mutant: args_under_the_heap programs/cxvm.cyr _cx_args_place "    _cx_brk_start = (at + 15) & (0 - 16);\n" => "" -> "V6"
# mutant: prog_left_open programs/cxvm.cyr - "if (argc() > 1) { sys_close(_cx_in); }" => "" -> "V3"
# mutant: no_room_check programs/cxvm.cyr _cx_args_place "if (at + l > _CX_MEM_SIZE - _CX_STACK_RESERVE)" => "if (at + l > _CX_MEM_SIZE + l)" -> "V5"
# mutant: cli_drops_args cbt/commands/build_run.cyr cmd_run "return run_binary_args(source, args);" => "return run_binary_args(source, 0);" -> "R1"
# mutant: win_drops_args cbt/build.cyr _win_run_timed "while (args != 0 && bi < vec_len(args))" => "while (args != 0 && bi < 0)" -> "W2"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/gate.inc"
G=cx_guest_command_line
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp"; exit 1; }
WP="$T/wine"
trap '_wine_down "$WP"; rm -rf "$T"' EXIT
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_DEFINES CYRIUS_DCE CYRIUS_PIE 2> /dev/null || true
export HOME="$T/home" CYRIUS_HOME="$T/home/.cyrius" CYRIUS_RESOLVED=1

mkdir -p "$T/bin" "$T/win" "$T/home" "$T/w"
cp "$CC" "$T/bin/cycc"
for f in src/main_cx.cyr:cycc_cx programs/cxvm.cyr:cxvm cbt/cyrius.cyr:cyrius; do
    ( cd "$ROOT" && "$CC" < "${f%%:*}" > "$T/bin/${f##*:}" 2> "$T/b.err" ) && [ -s "$T/bin/${f##*:}" ] \
        || { echo "FAIL: $G: ${f%%:*} does not build: $(grep -m1 error "$T/b.err" || true)"; exit 1; }
    chmod +x "$T/bin/${f##*:}"
done
VM="$T/bin/cxvm"
cat > "$T/show.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/args.cyr"
fn say(p): i64 { return sys_write(1, p, strlen(p)); }
args_init();
var i = 1;
while (argv(i) != 0) { say(argv(i)); say(";"); i = i + 1; }
var b[64];
var n = sys_read(0, &b, 64);
if (n > 0) { say("<"); sys_write(1, &b, n); }
if (n < 0) { say("closed"); }
sys_exit(argc());
EOF
cat > "$T/zero.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/args.cyr"
args_init();
if (argc() == 0) { sys_exit(40); }
if (streq(argv(0), "z.cyx") == 0) { sys_exit(1); }
sys_exit(argc());
EOF
# 6.9 MB of zero globals: the arguments have about 400 KB left
printf 'include "lib/syscalls.cyr"\nvar big: i64[862500];\nbig[862499] = 7;\nsys_exit(big[862499]);\n' > "$T/big.cyr"
cat > "$T/heap.cyr" << 'EOF'
include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/args.cyr"
args_init();
var a = argv(1);
var p = alloc(1000000);
var i = 0;
while (i < 1000000) { store8(p + i, 0); i = i + 1; }
if (streq(a, "kept") == 0) { sys_exit(1); }
alloc_reset();
p = alloc(1000);
store64(p, 0);
if (streq(argv(1), "kept") == 0 || argv(1) != a) { sys_exit(2); }
sys_exit(9);
EOF
for p in show zero big heap; do
    ( cd "$ROOT" && "$T/bin/cycc_cx" < "$T/$p.cyr" > "$T/w/$p.cyx" 2> "$T/b.err" ) \
        || { echo "FAIL: $G: $p.cyr does not build for cx: $(grep -m1 error "$T/b.err" || true)"; exit 1; }
done
cp "$T/w/zero.cyx" "$T/w/z.cyx"
cp "$T/w/show.cyx" "$T/w/-s.cyx"

is() { # <row> <want> <got>
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted [$2], got [$3] $(head -c 300 "$T/err" | tr '\n' ' ')"; fi
}
# in_w <stdin text> <command...>: in the work directory; stdout in $T/out, stderr in $T/err, the exit code in RC
in_w() { _in=$1; shift; RC=0; ( cd "$T/w" && printf '%s' "$_in" | "$@" ) > "$T/out" 2> "$T/err" || RC=$?; }

in_w typed "$VM" show.cyx one "two words" ""
is "V1 cxvm hands a guest its arguments and its own stdin" "4 one;two words;;<typed" "$RC $(cat "$T/out")"
in_w '' "$VM" z.cyx a
is "V1 argv(0) is the path as given" 2 "$RC"
RC=0; "$VM" < "$T/w/show.cyx" > "$T/out" 2> "$T/err" || RC=$?
is "V2 a program read from stdin: no arguments, and stdin at end of file" "0 " "$RC $(cat "$T/out")"
RC=0; ( cd "$T/w" && "$VM" show.cyx x <&- ) > "$T/out" 2> "$T/err" || RC=$?
is "V3 with fd 0 closed the guest's fd 0 is closed" "2 x;closed" "$RC $(cat "$T/out")"
in_w '' "$VM" none.cyx
is "V4 a file that is not there" "1 error: cxvm: cannot open 'none.cyx'" "$RC $(cat "$T/err")"
in_w '' "$VM" --x show.cyx
is "V4 an option" "1 error: cxvm: unknown option '--x' (usage: cxvm prog.cyx [args...], or cxvm < prog.cyx)" "$RC $(cat "$T/err")"
k100=$(head -c 100000 /dev/zero | tr '\0' a)
in_w '' "$VM" big.cyx "$k100" "$k100" "$k100" "$k100" "$k100"
is "V5 arguments that do not fit beside the image" "1 error: cxvm: the arguments of 'big.cyx' do not fit in the guest's memory beside it" "$RC $(cat "$T/err")"
in_w '' "$VM" big.cyx "$k100"
is "V5 the same program with less" 7 "$RC"
in_w '' "$VM" heap.cyx kept
is "V6 the guest's heap starts past its arguments" 9 "$RC"

in_w typed "$T/bin/cyrius" run show.cyx one "two words" --three
is "R1 cyrius run p.cyx" "4 one;two words;--three;<typed" "$RC $(cat "$T/out")"
in_w typed "$T/bin/cyrius" run -- -s.cyx one
is "R2 a .cyx whose name starts with a -" "2 one;<typed" "$RC $(cat "$T/out")"

WHY=""
if command -v wine > /dev/null 2>&1; then
    for f in src/main_win.cyr:cycc programs/cxvm.cyr:cxvm cbt/cyrius.cyr:cyrius; do
        ( cd "$ROOT" && CYRIUS_TARGET_WIN=1 "$CC" < "${f%%:*}" > "$T/win/${f##*:}.exe" 2> "$T/b.err" ) && [ -s "$T/win/${f##*:}.exe" ] \
            || bad "W: ${f%%:*} does not build for Windows: $(grep -m1 error "$T/b.err" || true)"
    done
    export WINEPREFIX="$WP" XDG_CACHE_HOME="$T/home/.cache" WINEDEBUG=-all WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d'
    timeout 120 wine cmd /c "exit 0" > /dev/null 2>&1 || true
    in_w typed timeout 120 wine "$T/win/cxvm.exe" show.cyx one "two words"
    is "W1 cxvm.exe hands a guest its arguments and its own stdin" "3 one;two words;<typed" "$RC $(cat "$T/out")"
    in_w typed timeout 120 wine "$T/win/cyrius.exe" run show.cyx one "two words" --three
    is "W2 cyrius.exe run p.cyx" "4 one;two words;--three;<typed" "$RC $(cat "$T/out")"
else WHY="; not run: the two Windows rows, no wine here (the cass leg runs W1's shape)"; fi

[ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G: $GATE_FAILS of $((GATE_FAILS + GATE_ROWS)) rows failed"; exit 1; }
[ "$GATE_ROWS" -ge 11 ] || { echo "FAIL: $G: only $GATE_ROWS rows ran"; exit 1; }
echo "PASS: $G: $GATE_ROWS rows$WHY"
