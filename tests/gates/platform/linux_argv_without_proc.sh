#!/bin/sh
# Gate: a Linux executable reads its command line and its environment from its INITIAL STACK — no
# /proc, no file descriptor — through the anchor its landing stores (6.7.21).
#
# THE BUG (issues/archived/2026-10-31-cyrius-linux-argv-needs-proc.md, found by owl's P(-1) audit). On Linux
# args_init() read argv only from /proc/self/cmdline, and getenv the environment only from
# /proc/self/environ. Where that open fails — a chroot or a minimal container without /proc, a
# process with no free descriptor (an inherited `ulimit -n`, fd exhaustion) — the program lost its
# whole command line (`args_init=-24 argc=0`) and saw every variable as unset, though the kernel
# always places argv and envp on the process's initial stack. macOS and agnos already read that
# stack through a parked register.
# THE FIX. A Linux executable's landing stores its entry stack pointer into the stdlib anchor
# `_args_sp0` (lib/syscalls_linux_common.cyr) as its first code, before any global initializer
# runs (`_x86_landing`, src/backend/x86/emit.cyr; EPARK_ARGS_SP0, src/backend/aarch64/emit.cyr,
# for the aarch64 cross and native compilers alike); args_init copies argv from there and
# `_env_load` flattens envp from there. A global, not a register: a `shared;` / `object;` image
# loaded by a foreign host has no landing (its loader stores no anchor), its anchor stays 0, and
# the stdlib falls back to /proc exactly as before. An `object;` program linked by cyrld
# (programs/cyrld.cyr) gets the store from cyrld's `_start`: the object names its anchor (a LOCAL
# STT_OBJECT, EMITELF_OBJ) and the stub stores the entry rsp into every module's copy before the
# first `_cyrius_init` (6.7.21, a27). CHANGELOG [6.7.21]
#
# ROWS (Linux only; anything else is a named SKIP, exit 77)
#   A1  the FILED repro verbatim (lib/{syscalls,alloc,string,fmt,io,args}.cyr before it, as the triage
#       built it) prints `args_init=21 argc=4` for `./argv one two three` — and the SAME line under
#       `ulimit -n 3` (it printed `args_init=-24 argc=0`). Control (anti-vacuous): the repro with the
#       anchor zeroed first — the /proc fallback — prints `args_init=-24 argc=0` under that limit.
#   A2  `unshare -r chroot` into a directory holding only the static binary (no /proc): the repro
#       prints `args_init=20 argc=4` (argv[0] is `/argv` there); the fallback control `args_init=-2
#       argc=0`. No user namespaces -> a named SKIP (exit 77).
#   A3  the initial-stack blob equals the /proc one, byte for byte, in ONE process (the probe reads
#       both: args_init, then the anchor zeroed and args_init again; env_block likewise) for: no
#       argument, one empty argument, three empty ones, 2,000 arguments, a 3 MB command line (a
#       raised stack limit; else a named SKIP), non-ASCII arguments (é, 日本, an emoji, a raw 0xFF).
#   A4  the entry shapes: `var r = main();` (the filed repro's), a bare `fn main` (the auto-call), a
#       top-level `var n = args_init();` initializer, and args read from a SPAWNED THREAD — each under
#       `ulimit -n 3`, so only the stack can answer.
#   A5  a `shared;` .so called from a C host (cc): its anchor is 0 and args_init reads /proc as before
#       (`anchor=0 args_init=9 argc=3`); with the host's descriptors used up first, the fallback's
#       -EMFILE (`args_init=-24 argc=0`). No cc -> a named SKIP.
#   A5c the filed repro as an `object;` module linked into an executable by cyrld
#       (programs/cyrld.cyr): `args_init=23 argc=4`, and the SAME under `ulimit -n 3` (it was
#       `args_init=-24 argc=0`: cyrld's `_start` stored no anchor and the object named none —
#       the argv lane's staged find, never filed — 6.7.21's a27); in a chroot without /proc
#       `args_init=22 argc=4`. Control: the anchor zeroed first, `args_init=-24 argc=0`.
#   A5d two modules, each link order, under `ulimit -n 3`: a stdlib module (args, getenv) and one with
#       its own anchor — zero (.bss) or with a value (.data) — or none (no stdlib): argv, the variable
#       and the other module's anchor (`aux_argc=4`: its own copy was stored too) all read.
#   A5e the object's symbol table (readelf): `_args_sp0` is symbol 5, an 8-byte LOCAL OBJECT in .bss
#       (7) or .data (2), .symtab's sh_info 6, no readelf warning; a unit without one keeps sh_info 5
#       and no OBJECT symbol. The linked stub opens with the store (48 b8) — an anchor-less one with
#       its call (e8). No readelf -> a named SKIP.
#   A5f a C host (cc) links a cyrius object beside its OWN global `_args_sp0`: LOCAL, so no duplicate
#       definition, the host's value untouched and the object's anchor 0 (/proc). No cc -> a SKIP.
#   A6  aarch64 under qemu-aarch64 (a cross compiler built from src/main_aarch64.cyr here): every fd
#       used up under `ulimit -n 64`, then args_init + argc + getenv -> the whole command line and the
#       variable (qemu needs descriptors of its own, so the probe exhausts them itself); A3's whole
#       list of shapes (argv[0] only, one and three empty arguments, the non-ASCII four, 2,000
#       arguments, the 3 MB line, the 3,000-variable environment) read from the stack equal /proc's;
#       --pie; and the native compiler (src/main_aarch64_native.cyr, built by the cross) emits the
#       probe byte-identical to the cross. No qemu-aarch64 -> a named SKIP.
#   A7  getenv with every fd used up (`ulimit -n 64` and the probe's own opens), under `ulimit -n 3`
#       and in the chroot answers the variable (it answered unset); x86 --pie likewise.
#   A9  the compilers themselves (6.7.21: src/common/util.cyr declares the same anchor, so the
#       landing stores it for every Linux compiler build): in the chroot `cycc --version` prints the
#       version (it compiled stdin into an ELF), CYRIUS_PIE=1 gives an ET_DYN image and CYRIUS_HOME's
#       stdlib include resolves (`cannot open include file`); under `ulimit -n 3` cycc, the aarch64
#       cross, the Linux-hosted cx and PE compilers print their versions. (The native aarch64 one
#       is pi's: qemu needs descriptors of its own.)
#   A9e a one-entry environment (`env -i A=1`), whose string ends just below the stack's top: cycc
#       compiles, `env -i CYRIUS_PIE=1` is honoured, and the stdlib getenv answers / misses cleanly.
#   A8  the CLI, built as it ships, in the chroot: `CYRIUS_HOME=/zz/home cyrius which` prints
#       /zz/home/bin/cycc (cbt/core.cyr's `_cbt_environ` read /proc/self/environ itself, so the CLI
#       had no environment there: `error: which: no cycc found (looked ... in /root/.cyrius/bin`).
#   A10 the compiler's /proc FALLBACK, through the seed's gen1 (bootstrap/asm -> cybs -> gen1, as
#       scripts/seed-derive-cycc.sh builds it). cybs emits no landing store, so gen1 is the one
#       compiler whose three readers still take /proc — and nothing else drives that code now.
#       A10c (anti-vacuous): under `ulimit -n 3` gen1's --version is unseen (an ELF), so gen1 has
#       no anchor and the rows ran /proc. `gen1 --version` and `gen1 <300 B> --version` print the
#       version (_cmdline_read); `env -i PAD=<9000 B>` then CYRIUS_PIE=1 -> ET_DYN, CYRIUS_TARGET_WIN=1
#       -> MZ, neither -> ET_EXEC (_read_env past 8 KB); `env -i CYRIUS_HOME=<h>` resolves a stdlib
#       include (_env_scan_homes). The fuller /proc matrices run gen1 too: include_fallback_cyrius_home,
#       compiler_reads_whole_environment, emit_js_per_host_fork axis 5.
#
# MUTATION LEDGER (6.7.21, a scratch copy of src/ lib/ and this gate, build/cycc rebuilt from each
# mutant by the tree's compiler, gate re-run):
#   src/main.cyr's landing store removed                     -> 26 rows RED: A1 (ulimit -n 3), A2,
#                                                               every A3, every A4, every A7, A8 and
#                                                               every A9 (the compilers cycc builds
#                                                               lose their anchor too)
#   the store moved after EMIT_GVAR_INITS (src/main.cyr)     -> 19 rows RED: A1 (ulimit -n 3), A2,
#                                                               every A3, A4 but the bare fn main (its
#                                                               auto-call runs after), every A7, A8,
#                                                               A9's PE and aarch64-cross --version
#                                                               (their flags are read in a global
#                                                               initializer; cycc's and cx's later)
#   EPARK_ARGS_SP0's call removed from src/main_aarch64.cyr  -> 10 rows RED: every A6 (the two
#                                                               getenv rows, A3's seven shapes, the
#                                                               native compiler's probe now differs)
#   lib/io.cyr's Linux envp arm removed (getenv via /proc)   -> 6 rows RED: every A7, A6's two getenv rows
#                                                               (and A8, once it existed)
#   cbt/core.cyr's `_cbt_environ` back to its /proc read      -> 1 row RED: A8
#   the compiler's three stack reads removed (_cmdline_read,  -> 8 rows RED: every A9
#   _read_env, _env_scan_homes)                                (A9e stays green: /proc)
#   _read_env_vec reading `entry[len(name)]` before the match -> 2 rows RED: A9e's cycc rows (rc 139)
#   the compiler's three /proc arms gutted at once (a return -> 5 rows RED: A10's two --version rows,
#   before each open: _cmdline_read, _read_env,                  CYRIUS_PIE, CYRIUS_TARGET_WIN and
#   _env_scan_homes; 6.7.21's review — before A10 no gate        CYRIUS_HOME (A10c and the control stay
#   went RED under it)                                           green); and the gen1 rows elsewhere:
#                                                                compiler_reads_whole_environment 12,
#                                                                emit_js_per_host_fork axis 5 5,
#                                                                include_fallback_cyrius_home 32
#   cyrld's `_start` stores no anchor (programs/cyrld.cyr,   -> 11 rows RED: A5c's ulimit and chroot rows,
#   the store loop's arm never taken; 6.7.21's a27)             every A5d run, A5e's two stub rows
#   cyrld stores only the first module's anchor              -> 6 rows RED: A5d's aux_argc in every link
#                                                               but lm2 + auxn (that one has no other anchor)
#   cyrld's .bss placed as if the stub held no stores        -> 2 rows RED: A5d auxb + lm2 (rc 139: the
#   (set_data_vas: 5 * MOD_COUNT + 9, the old size)             store lands on the stub), A5e's past-the-file row
#   EMITELF_OBJ names no anchor (src/backend/x86/fixup.cyr)  -> 14 rows RED: as cyrld's, plus A5e's symbol rows
#   the anchor GLOBAL (st_info 0x11) at symbol 5, sh_info 6  -> 12 rows RED: cyrld refuses every A5d link
#                                                               (a duplicate strong definition), A5e's symbol rows
#   the same with sh_info 5 (a GLOBAL ld honours)            -> 15 rows RED: as above, and A5f (ld: multiple
#                                                               definition of `_args_sp0`)
#
# Nothing is written inside the tree: every probe and binary lives in a mktemp -d.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
VER=$(cat "$ROOT/VERSION")
G=linux_argv_without_proc
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (the Linux landing and lib/args.cyr's Linux arm)"; exit 77; fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0
fails=0
skips=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
skip() { echo "  SKIP: $1"; skips=1; }
# $1 compiler (may carry a runner prefix), $2 source, $3 output: "yes" or why not.
build() {
    rc=0
    $1 < "$2" > "$3" 2> "$3.err" || rc=$?
    chmod +x "$3" 2>/dev/null
    if [ "$rc" = 0 ] && [ -s "$3" ]; then echo yes; else echo "no (rc $rc: $(grep -v 'unreachable fns' "$3.err" | tr '\n' ' ' | cut -c1-200))"; fi
}
# Run a command from directory $1 under `ulimit -n $2` ("" = no limit); its stdout, or rc=N. The
# limit is set inside the capture, after its pipe and the 2>&1 exist (a shell under `ulimit -n 3`
# can make neither).
runin() {
    _dir=$1; _lim=$2; shift 2
    (
        cd "$_dir" || exit 1
        rc=0
        if [ -n "$_lim" ]; then out=$( (ulimit -n "$_lim" && exec "$@") 2>&1) || rc=$?
        else out=$("$@" 2>&1) || rc=$?; fi
        if [ "$rc" != 0 ]; then echo "rc=$rc $out"; else printf '%s' "$out"; fi
    )
}
LIBS='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/io.cyr"
include "lib/args.cyr"'

# ---- the probes --------------------------------------------------------------------------------
# A1: the filed repro verbatim, the six libs before it.
REPRO=docs/development/issues/repros/2026-10-31-cyrius-argv-without-proc.cyr
{ printf '%s\n' "$LIBS"; cat "$REPRO"; } > "$D/repro.cyr"
# The fallback control: the same with the anchor zeroed as main's first statement.
{ printf '%s\n' "$LIBS"; sed 's/^    var rc = args_init();$/    _args_sp0 = 0;\n    var rc = args_init();/' "$REPRO"; } > "$D/reprop.cyr"
check "A1c the control differs from the repro in exactly the zeroing line" 1 \
    "$(diff "$D/repro.cyr" "$D/reprop.cyr" | grep -c '^>' | tr -d ' ')"
# A3: one process reads both: the initial stack, then /proc (the anchor zeroed), argv and environ.
cat > "$D/cmp.cyr" <<EOF
$LIBS
fn main(): i64 {
    var sp = _args_sp0;
    var r1 = args_init();
    var b1 = _args_base;
    var l1 = _args_len;
    var c1 = argc();
    var el1 = 0;
    var e1 = env_block(&el1);
    _args_sp0 = 0;
    var r2 = args_init();
    var b2 = _args_base;
    var l2 = _args_len;
    _env_len = 0 - 1;
    _env_blk = 0;
    var el2 = 0;
    var e2 = env_block(&el2);
    _args_sp0 = sp;
    var asame = 0;
    if (l1 == l2) { if (memeq(b1, b2, l1) == 1) { asame = 1; } }
    if (l1 == 0) { if (l2 == 0) { asame = 1; } }
    var esame = 0;
    if (el1 == el2) { if (el1 == 0) { esame = 1; } else { if (memeq(e1, e2, el1) == 1) { esame = 1; } } }
    var an = 0;
    if (sp != 0) { an = 1; }
    print("anchor=", 7); fmt_int(an);
    print(" stack=", 7); fmt_int(r1);
    print(" proc=", 6); fmt_int(r2);
    print(" argc=", 6); fmt_int(c1);
    if (asame == 1) { print(" args=same", 10); } else { print(" args=DIFFER", 12); }
    if (esame == 1) { print(" env=same", 9); } else { print(" env=DIFFER", 11); }
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
# A6 / A7: every fd used up first, then args and an env var — run under `ulimit -n 64` (this box allows
# 524,288; qemu needs a few descriptors of its own, so its rows cannot take A1's `ulimit -n 3`).
cat > "$D/nofd.cyr" <<EOF
$LIBS
fn main(): i64 {
    var k = 0;
    while (k < 100000) {
        if (sys_open("/dev/null", 0, 0) < 0) { k = 100000; }
        k = k + 1;
    }
    var r = args_init();
    print("args_init=", 10); fmt_int(r);
    print(" argc=", 6); fmt_int(argc());
    print(" last=", 6);
    var l = argv(argc() - 1);
    if (l != 0) { print(l, strlen(l)); }
    var v = getenv("ARGVQ");
    print(" ARGVQ=", 7);
    if (v != 0) { print(v, strlen(v)); } else { print("(unset)", 7); }
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
# A4: a bare fn main (the auto-call).
cat > "$D/bare.cyr" <<EOF
$LIBS
fn main(): i64 {
    var r = args_init();
    print("args_init=", 10); fmt_int(r);
    print(" argc=", 6); fmt_int(argc());
    print("\n", 1);
    return 0;
}
EOF
# A4: args_init as the first top-level initializer (it runs inside the gvar-init block).
cat > "$D/toplevel.cyr" <<EOF
$LIBS
var n0 = args_init();
var c0 = argc();
print("args_init=", 10); fmt_int(n0);
print(" argc=", 6); fmt_int(c0);
print("\n", 1);
syscall(SYS_EXIT, 0);
EOF
# A4: args read on a spawned thread.
cat > "$D/thread.cyr" <<EOF
$LIBS
include "lib/thread.cyr"
var t_r = 0 - 99;
var t_n = 0 - 99;
fn worker(arg): i64 {
    t_r = args_init();
    t_n = argc();
    return 0;
}
fn main(): i64 {
    alloc_init();
    var t = thread_create(&worker, 0);
    if (t == 0) { print("thread_create failed\n", 21); return 1; }
    thread_join(t);
    print("thread args_init=", 17); fmt_int(t_r);
    print(" argc=", 6); fmt_int(t_n);
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF

echo "x86_64"
for p in repro reprop cmp nofd bare toplevel thread; do
    check "$p builds" yes "$(build "$CC" "$D/$p.cyr" "$D/$p")"
done
mkdir -p "$D/x" && cp "$D/repro" "$D/x/argv" && cp "$D/reprop" "$D/x/argvp"
check "A1 the filed repro" "args_init=21 argc=4" "$(runin "$D/x" "" ./argv one two three)"
check "A1 the filed repro under ulimit -n 3 (no fd for /proc)" "args_init=21 argc=4" "$(runin "$D/x" 3 ./argv one two three)"
check "A1c control: the /proc fallback under ulimit -n 3 is the open's -EMFILE" "args_init=-24 argc=0" \
    "$(runin "$D/x" 3 ./argvp one two three)"

# A2 / A7: a chroot holding only the binary — no /proc.
if unshare -r true 2>/dev/null; then
    J="$D/jail"
    mkdir -p "$J" && cp "$D/repro" "$J/argv" && cp "$D/reprop" "$J/argvp" && cp "$D/nofd" "$J/nofd"
    check "A2 the jail holds no /proc" no "$( [ -e "$J/proc" ] && echo yes || echo no)"
    rc=0; out=$(unshare -r chroot "$J" /argv one two three 2>&1) || rc=$?
    check "A2 the filed repro in a chroot without /proc" "args_init=20 argc=4" "$out"
    rc=0; out=$(unshare -r chroot "$J" /argvp one two three 2>&1) || rc=$?
    check "A2c control: the /proc fallback there is the open's -ENOENT" "args_init=-2 argc=0" "$out"
    rc=0; out=$(ARGVQ=jailed unshare -r chroot "$J" /nofd a b 2>&1) || rc=$?
    check "A7 getenv (and argv) in the chroot, no fd left either" "args_init=10 argc=3 last=b ARGVQ=jailed" "$out"
    # A8: the CLI (cbt/cyrius.cyr, built as it ships: CYRIUS_DCE=1) reads its own environment through
    # env_block too. It read /proc/self/environ itself, so in the chroot CYRIUS_HOME was ignored:
    # `which` looked in /root/.cyrius/bin (or $HOME's) and found nothing.
    rc=0; CYRIUS_DCE=1 "$CC" < cbt/cyrius.cyr > "$J/cyrius" 2> "$D/cli.err" || rc=$?
    chmod +x "$J/cyrius"
    check "A8 the CLI builds" 0 "$rc"
    mkdir -p "$J/zz/home/bin" && cp "$CC" "$J/zz/home/bin/cycc"
    rc=0; out=$(CYRIUS_HOME=/zz/home unshare -r chroot "$J" /cyrius which 2>&1) || rc=$?
    check "A8 the CLI in the chroot honours CYRIUS_HOME (cyrius which)" "/zz/home/bin/cycc" "$out"
    # A9: the compiler itself (it declares the same anchor, src/common/util.cyr): its flags, its
    # CYRIUS_* knobs and its CYRIUS_HOME stdlib come from the stack. It read none of them there:
    # `--version` compiled stdin into an ELF, and the include below was `cannot open`.
    cp "$CC" "$J/cycc"
    mkdir -p "$J/h/versions/$VER/lib"
    printf 'fn seven(): i64 { return 7; }\n' > "$J/h/versions/$VER/lib/a9seven.cyr"
    printf 'include "lib/a9seven.cyr"\nvar x = seven();\nsyscall(60, x);\n' > "$D/a9.cyr"
    rc=0; out=$(unshare -r chroot "$J" /cycc --version < /dev/null 2>&1) || rc=$?
    check "A9 cycc --version in the chroot" "cycc $VER" "$out"
    rc=0; CYRIUS_PIE=1 CYRIUS_HOME=/h unshare -r chroot "$J" /cycc < "$D/a9.cyr" > "$D/a9" 2> "$D/a9.err" || rc=$?
    check "A9 cycc in the chroot: CYRIUS_HOME's stdlib include builds" 0 "$rc"
    check "A9 and CYRIUS_PIE=1 is honoured (an ET_DYN image)" 3 "$(od -An -tu2 -j16 -N2 "$D/a9" 2>/dev/null | tr -d ' ')"
    chmod +x "$D/a9"
    rc=0; "$D/a9" || rc=$?
    check "A9 and the program runs (exit 7)" 7 "$rc"
else
    skip "A2 A2c A7(chroot) A8 A9(chroot) — user namespaces are unavailable here (unshare -r failed)"
fi
# A9: every Linux-hosted compiler reads its flags with no free descriptor.
check "A9 cycc --version under ulimit -n 3" "cycc $VER" "$(runin "$D" 3 "$CC" --version < /dev/null)"
# A9e: the environment is the LAST thing on the stack, so its last string ends a few bytes below
# the top of the mapping: a one-entry environment shorter than a knob's name is where a walk that
# reads past an entry faults (the first cut of this fix read `entry[len(name)]` before matching:
# `env -i A=1 cycc` was SIGSEGV, rc 139). The knob read from that last entry is honoured.
# Run as `./cy` from $D: the program's path is the string above the environment, and a long one
# (an absolute $CC) gives an over-read room to land in, which hid the fault.
printf 'var x = 5;\nsyscall(60, x);\n' > "$D/a9e.cyr"
cp "$CC" "$D/cy"
rc=0; (cd "$D" && env -i A=1 ./cy < a9e.cyr > a9e 2> a9e.err) || rc=$?
check "A9e env -i A=1: cycc compiles (a one-entry environment)" 0 "$rc"
rc=0; (cd "$D" && env -i CYRIUS_PIE=1 ./cy < a9e.cyr > a9ep 2> a9ep.err) || rc=$?
check "A9e env -i CYRIUS_PIE=1: compiles, and the knob is read (ET_DYN)" "0 3" "$rc $(od -An -tu2 -j16 -N2 "$D/a9ep" 2>/dev/null | tr -d ' ')"
check "A9e env -i A=1: getenv of a longer unset name is 0, argv whole" "args_init=12 argc=3 last=bb ARGVQ=(unset)" \
    "$(cd "$D" && env -i A=1 ./nofd a bb 2>&1)"
check "A9e env -i ARGVQ=z: getenv of the one entry" "args_init=12 argc=3 last=bb ARGVQ=z" \
    "$(cd "$D" && env -i ARGVQ=z ./nofd a bb 2>&1)"
mkdir "$D/cc"
for a9 in $(drivers here=direct driver!=main); do
    rc=0; drv_cc "$a9" "$D/cc" || rc=$?
    check "A9 the Linux-hosted $a9 compiler builds" 0 "$rc"
    want=$(runin "$D" "" "$D/cc/$a9" --version < /dev/null)   # with every descriptor
    case $want in cycc*" $VER") ;; *) want="cycc... $VER, not '$want'" ;; esac
    check "A9 $a9 --version under ulimit -n 3" "$want" "$(runin "$D" 3 "$D/cc/$a9" --version < /dev/null)"
done

# A10: the compiler's /proc fallback, through the seed's gen1 (the one compiler built without the
# landing store: cybs emits none). CHANGELOG [6.7.21]
g1=no
{ bootstrap/asm < bootstrap/cybs.cyr > "$D/cybs" 2> "$D/g1.err" && chmod +x "$D/cybs" \
    && "$D/cybs" < src/main.cyr > "$D/gen1" 2>> "$D/g1.err" && [ -s "$D/gen1" ] && chmod +x "$D/gen1" && g1=yes; }
check "A10 gen1 builds (seed -> cybs -> gen1)" yes "$g1"
if [ "$g1" = yes ]; then
    # The output file is opened BEFORE the limit (a shell under `ulimit -n 3` can open nothing).
    ( exec > "$D/g1c"; ulimit -n 3 && exec "$D/gen1" --version ) < /dev/null 2> /dev/null
    check "A10c control: gen1 has no anchor — under ulimit -n 3 its /proc read fails, --version is unseen (an ELF)" \
        "177 E L F" "$(od -An -N4 -c "$D/g1c" | tr -s ' ' | sed 's/^ //; s/ $//')"
    check "A10 gen1 --version (_cmdline_read's /proc arm)" "cycc $VER" "$(runin "$D" "" "$D/gen1" --version < /dev/null)"
    L300=$(awk 'BEGIN { s = ""; for (i = 0; i < 300; i++) s = s "z"; print s }')
    check "A10 gen1 <a 300-byte argument> --version (the /proc read is whole)" "cycc $VER" \
        "$(runin "$D" "" "$D/gen1" "$L300" --version < /dev/null)"
    P9K=$(awk 'BEGIN { s = ""; for (i = 0; i < 9000; i++) s = s "x"; print s }')
    rc=0; env -i PAD="$P9K" CYRIUS_PIE=1 "$D/gen1" < "$D/a9e.cyr" > "$D/g1p" 2> /dev/null || rc=$?
    check "A10 env -i PAD=<9000 B> CYRIUS_PIE=1 gen1: ET_DYN (_read_env's /proc arm past 8 KB)" "0 3" \
        "$rc $(od -An -tu2 -j16 -N2 "$D/g1p" 2>/dev/null | tr -d ' ')"
    rc=0; env -i PAD="$P9K" CYRIUS_TARGET_WIN=1 "$D/gen1" < "$D/a9e.cyr" > "$D/g1w" 2> /dev/null || rc=$?
    check "A10 env -i PAD=<9000 B> CYRIUS_TARGET_WIN=1 gen1: a PE" "0 MZ" "$rc $(head -c 2 "$D/g1w")"
    rc=0; env -i PAD="$P9K" "$D/gen1" < "$D/a9e.cyr" > "$D/g1e" 2> /dev/null || rc=$?
    check "A10 control: env -i PAD=<9000 B> gen1, no selector: ET_EXEC" "0 2" \
        "$rc $(od -An -tu2 -j16 -N2 "$D/g1e" 2>/dev/null | tr -d ' ')"
    mkdir -p "$D/h10/versions/$VER/lib"
    printf 'fn ten(): i64 { return 10; }\n' > "$D/h10/versions/$VER/lib/a10ten.cyr"
    printf 'include "lib/a10ten.cyr"\nvar x = ten();\nsyscall(60, x);\n' > "$D/a10.cyr"
    rc=0; (cd "$D" && env -i CYRIUS_HOME="$D/h10" "$D/gen1" < a10.cyr > a10 2> a10.err) || rc=$?
    xrc=x; [ "$rc" = 0 ] && { chmod +x "$D/a10"; xrc=0; "$D/a10" || xrc=$?; }
    check "A10 env -i CYRIUS_HOME=<h> gen1: the stdlib include resolves, exit 10 (_env_scan_homes' /proc arm)" \
        "0 10" "$rc $xrc"
fi

# A3 (and A6 under qemu): the stack blob equals the /proc blob, args and environment, in one
# process. CMPTAG names the rows, CMPDIR holds the probe `p`, CMPRUN is its runner ("" or
# qemu-aarch64 — one word, expanded unquoted).
mkdir -p "$D/c" && cp "$D/cmp" "$D/c/p"
# $1 label, $2 expected argc, $3.. the arguments
cmprow() {
    _l=$1; _n=$2; shift 2
    _o=$(runin "$CMPDIR" "" $CMPRUN ./p "$@")
    _want_len=$(printf '%s' "$_o" | sed -n 's/.* proc=\([0-9-]*\) .*/\1/p')
    check "$CMPTAG $_l" "anchor=1 stack=$_want_len proc=$_want_len argc=$_n args=same env=same" "$_o"
}
# The whole list of shapes, for one probe and runner.
cmprows() {
    cmprow "argv[0] only" 1
    cmprow "one empty argument" 2 ""
    cmprow "three empty arguments" 4 "" "" ""
    cmprow "non-ASCII: é, 日本, an emoji, a raw 0xFF" 5 "$(printf 'caf\303\251')" "$(printf '\346\227\245\346\234\254')" \
        "$(printf '\360\237\230\200')" "$(printf 'x\377y')"
    set --
    i=0
    while [ "$i" -lt 2000 ]; do set -- "$@" "a$i"; i=$((i + 1)); done
    cmprow "2,000 arguments" 2001 "$@"
    set --
    # A command line past the /proc path's first 2 MiB buffer: 30 x 100,000 bytes.
    am=$( (ulimit -s unlimited 2>/dev/null || ulimit -s "$(ulimit -Hs)" 2>/dev/null; getconf ARG_MAX) 2>/dev/null)
    case $am in ''|*[!0-9]*) am=0 ;; esac
    if [ "$am" -ge 3500000 ]; then
        BIG=$(awk 'BEGIN { s = ""; for (i = 0; i < 100000; i++) s = s "a"; print s }')
        o=$( (ulimit -s unlimited 2>/dev/null || ulimit -s "$(ulimit -Hs)" 2>/dev/null
              set --; i=0; while [ "$i" -lt 30 ]; do set -- "$@" "$BIG"; i=$((i + 1)); done
              cd "$CMPDIR" && $CMPRUN ./p "$@") 2>&1) || true
        check "$CMPTAG a 3 MB command line" "anchor=1 stack=$((4 + 30 * 100001)) proc=$((4 + 30 * 100001)) argc=31 args=same env=same" "$o"
    else
        skip "$CMPTAG 3 MB — the stack limit cannot be raised far enough (ARG_MAX $am)"
    fi
    check "$CMPTAG an environment of 3,000 extra variables matches /proc" "anchor=1 stack=4 proc=4 argc=1 args=same env=same" \
        "$(cd "$CMPDIR" && env $(i=0; while [ "$i" -lt 3000 ]; do printf 'ARGVQ_%d=v%d ' "$i" "$i"; i=$((i + 1)); done) $CMPRUN ./p 2>&1)"
}
CMPTAG=A3; CMPDIR="$D/c"; CMPRUN=""
cmprows

# A4: the entry shapes, under ulimit -n 3 (only the stack can answer there).
mkdir -p "$D/e" && cp "$D/repro" "$D/e/r" && cp "$D/bare" "$D/e/b" && cp "$D/toplevel" "$D/e/t" && cp "$D/thread" "$D/e/th"
check "A4 var r = main(); (the filed repro's shape)" "args_init=8 argc=3" "$(runin "$D/e" 3 ./r x y)"
check "A4 a bare fn main (the auto-call)" "args_init=8 argc=3" "$(runin "$D/e" 3 ./b x y)"
check "A4 a top-level var n = args_init(); initializer" "args_init=8 argc=3" "$(runin "$D/e" 3 ./t x y)"
check "A4 args read on a spawned thread" "thread args_init=9 argc=3" "$(runin "$D/e" 3 ./th x y)"

# A7: getenv with no fd left, static and --pie.
mkdir -p "$D/n" && cp "$D/nofd" "$D/n/q"
check "A7 getenv and argv with every fd used up" "args_init=9 argc=3 last=bb ARGVQ=hello" \
    "$(export ARGVQ=hello; runin "$D/n" 64 ./q a bb)"
check "A7 the same under ulimit -n 3" "args_init=9 argc=3 last=bb ARGVQ=hello" \
    "$(export ARGVQ=hello; runin "$D/n" 3 ./q a bb)"
check "nofd --pie builds" yes "$(build "env CYRIUS_PIE=1 $CC" "$D/nofd.cyr" "$D/n/qp")"
check "A7 --pie: getenv and argv with every fd used up" "args_init=10 argc=3 last=bb ARGVQ=pie" \
    "$(export ARGVQ=pie; runin "$D/n" 64 ./qp a bb)"

# A5: a shared; object in a C host falls back to /proc.
if command -v cc > /dev/null 2>&1; then
    cat > "$D/so.cyr" <<'EOF'
shared;
include "lib/syscalls.cyr"
include "lib/args.cyr"
fn so_args_init(): i64 { return args_init(); }
fn so_argc(): i64 { return argc(); }
fn so_anchor(): i64 { return _args_sp0; }
EOF
    cat > "$D/host.c" <<'EOF'
#include <dlfcn.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
int main(int argc, char **argv) {
    void *h = dlopen("./a.so", RTLD_NOW);
    if (!h) { printf("dlopen: %s\n", dlerror()); return 1; }
    long (*ai)(void) = (long (*)(void))dlsym(h, "so_args_init");
    long (*ac)(void) = (long (*)(void))dlsym(h, "so_argc");
    long (*an)(void) = (long (*)(void))dlsym(h, "so_anchor");
    if (!ai || !ac || !an) { printf("dlsym failed\n"); return 1; }
    if (argc > 1 && strcmp(argv[1], "nofd") == 0) { while (open("/dev/null", O_RDONLY) >= 0) { } }
    long r = ai();
    printf("anchor=%ld args_init=%ld argc=%ld\n", an(), r, ac());
    return 0;
}
EOF
    mkdir -p "$D/s"
    check "A5 the shared; object builds" yes "$(build "$CC" "$D/so.cyr" "$D/s/a.so")"
    rc=0; cc -o "$D/s/h" "$D/host.c" -ldl > "$D/cc.out" 2>&1 || rc=$?
    check "A5 the C host builds" 0 "$rc"
    check "A5 a shared; object has no landing: anchor 0, args_init reads /proc" "anchor=0 args_init=9 argc=3" \
        "$(runin "$D/s" "" ./h x yy)"
    check "A5 and with the host's fds used up, the fallback's -EMFILE" "anchor=0 args_init=-24 argc=0" \
        "$(runin "$D/s" "" ./h nofd)"
else
    skip "A5 — no cc to build the C host"
fi
# A5c: an `object;` program linked by cyrld — its `_start` stores the anchor (6.7.21, a27).
check "A5c cyrld builds" yes "$(build "$CC" programs/cyrld.cyr "$D/cyrld")"
{ printf 'object;\n%s\n' "$LIBS"; cat "$REPRO"; } > "$D/lm.cyr"
{ printf 'object;\n'; cat "$D/reprop.cyr"; } > "$D/lmp.cyr"
check "A5c the filed repro as an object; module builds" yes "$(build "$CC" "$D/lm.cyr" "$D/lm.o")"
check "A5c its control (the anchor zeroed first) builds" yes "$(build "$CC" "$D/lmp.cyr" "$D/lmp.o")"
mkdir -p "$D/l"
rc=0; "$D/cyrld" -o "$D/l/linked" "$D/lm.o" > "$D/ld.out" 2>&1 || rc=$?
check "A5c cyrld links it" 0 "$rc"
rc=0; "$D/cyrld" -o "$D/l/linkedp" "$D/lmp.o" > "$D/ldp.out" 2>&1 || rc=$?
check "A5c cyrld links the control" 0 "$rc"
check "A5c the filed repro, cyrld-linked" "args_init=23 argc=4" "$(runin "$D/l" "" ./linked one two three)"
check "A5c and under ulimit -n 3: read from the stack the stub's anchor store points at" "args_init=23 argc=4" \
    "$(runin "$D/l" 3 ./linked one two three)"
check "A5c control: the /proc fallback there is the open's -EMFILE" "args_init=-24 argc=0" \
    "$(runin "$D/l" 3 ./linkedp one two three)"
if unshare -r true 2>/dev/null; then
    mkdir -p "$D/lj" && cp "$D/l/linked" "$D/lj/linked"
    rc=0; out=$(unshare -r chroot "$D/lj" /linked one two three 2>&1) || rc=$?
    check "A5c the cyrld-linked repro in a chroot without /proc" "args_init=22 argc=4" "$out"
else
    skip "A5c (chroot) — user namespaces are unavailable here (unshare -r failed)"
fi
# A5d: two modules. lm2 carries the stdlib (args, getenv) and calls aux_argc in the other module; auxb
# declares its own anchor (zero: .bss), auxd one with a value (.data), auxn none (a module without the
# stdlib). Every anchor is stored, in either link order, and an anchor-less module links as before.
cat > "$D/lm2.cyr" <<EOF
object;
$LIBS
fn main(): i64 {
    var r = args_init();
    print("args_init=", 10); fmt_int(r);
    print(" argc=", 6); fmt_int(argc());
    print(" aux_argc=", 10); fmt_int(aux_argc());
    var v = getenv("ARGVQ");
    print(" ARGVQ=", 7);
    if (v != 0) { print(v, strlen(v)); } else { print("(unset)", 7); }
    print("\n", 1);
    return 0;
}
var r = main();
syscall(SYS_EXIT, r);
EOF
printf 'object;\nvar _args_sp0 = 0;\nfn aux_argc(): i64 {\n    if (_args_sp0 == 0) { return 0 - 1; }\n    return load64(_args_sp0);\n}\n' > "$D/auxb.cyr"
printf 'object;\nvar _args_sp0 = 1;\nfn aux_argc(): i64 {\n    if (_args_sp0 == 1) { return 0 - 1; }\n    return load64(_args_sp0);\n}\n' > "$D/auxd.cyr"
printf 'object;\nfn aux_argc(): i64 { return 7; }\n' > "$D/auxn.cyr"
for p in lm2 auxb auxd auxn; do
    check "A5d $p.o builds" yes "$(build "$CC" "$D/$p.cyr" "$D/$p.o")"
done
for pair in "lm2 auxb" "auxb lm2" "auxd lm2" "lm2 auxd" "lm2 auxn" "auxn lm2"; do
    set -- $pair
    case "$1 $2" in *auxn*) want=7 ;; *) want=4 ;; esac
    mkdir -p "$D/l/$1_$2"
    rc=0; "$D/cyrld" -o "$D/l/$1_$2/lk" "$D/$1.o" "$D/$2.o" > "$D/ld2.out" 2>&1 || rc=$?
    check "A5d cyrld links $1.o $2.o" 0 "$rc"
    check "A5d $1.o $2.o under ulimit -n 3: argv, getenv and the other module's own anchor" \
        "args_init=19 argc=4 aux_argc=$want ARGVQ=two" "$(export ARGVQ=two; runin "$D/l/$1_$2" 3 ./lk one two three)"
done
check "A5d lm2.o auxb.o without a limit" "args_init=19 argc=4 aux_argc=4 ARGVQ=two" \
    "$(export ARGVQ=two; runin "$D/l/lm2_auxb" "" ./lk one two three)"
# A5e: the object's symbol table (cycc's `object;` writer, EMITELF_OBJ): the anchor is a LOCAL STT_OBJECT of 8
# bytes in .bss (section 7) or .data (2), symbol 5, so .symtab's sh_info (the first global) is 6; a unit
# without one keeps its old table (sh_info 5, no OBJECT). The stub of an anchor-less link starts with the
# first `call` (e8), one with an anchor with `movabs rax` (48 b8).
if command -v readelf > /dev/null 2>&1; then
    symrow() { readelf -sW "$1" 2>&1 | awk '$8 == "_args_sp0" { print $1, $3, $4, $5, $7 }'; }
    shinfo() { readelf -SW "$1" 2>&1 | awk '$2 == ".symtab" || $3 == ".symtab" { print $(NF - 1) }'; }
    nobj() { readelf -sW "$1" 2>&1 | awk '$4 == "OBJECT"' | wc -l | tr -d ' '; }
    check "A5e lm.o: _args_sp0 is symbol 5, 8 bytes, a LOCAL OBJECT in .bss" "5: 8 OBJECT LOCAL 7" "$(symrow "$D/lm.o")"
    check "A5e lm.o: .symtab's first global is 6" 6 "$(shinfo "$D/lm.o")"
    check "A5e auxd.o: an anchor with a value is in .data" "5: 8 OBJECT LOCAL 2" "$(symrow "$D/auxd.o")"
    check "A5e auxn.o: no anchor, no OBJECT symbol, the first global still 5" "0 5" "$(nobj "$D/auxn.o") $(shinfo "$D/auxn.o")"
    check "A5e readelf reads lm.o's table without a warning" 0 "$(readelf -sW "$D/lm.o" 2>&1 | grep -ci 'warning' || true)"
else
    skip "A5e — no readelf to read the object's symbol table"
fi
# stub <elf> <n>: the first n bytes at its entry point (an ET_EXEC at 0x400000, the file mapped from offset 0).
stub() { e=$(od -An -tx8 -j24 -N8 "$1" | tr -d ' '); od -An -tx1 -j$((0x$e - 0x400000)) -N"$2" "$1" | tr -d ' '; }
check "A5e the stub of lm.o's link stores the anchor first (movabs rax; mov [rax], rsp)" "48b8 488920" \
    "$(stub "$D/l/linked" 2) $(stub "$D/l/linked" 13 | cut -c21-26)"
# The anchor a stub stores to lies in the zero-filled memory past the file's bytes (p_filesz), never over the
# stub itself: auxb's anchor is the first byte of the merged .bss, which starts past the stub (stub_bytes).
e=$(od -An -tx8 -j24 -N8 "$D/l/auxb_lm2/lk" | tr -d ' ')
av=$(od -An -tx8 -j$((0x$e - 0x400000 + 2)) -N8 "$D/l/auxb_lm2/lk" | tr -d ' ')
fz=$(od -An -tx8 -j96 -N8 "$D/l/auxb_lm2/lk" | tr -d ' ')
check "A5e auxb.o lm2.o: the first anchor (auxb's, .bss offset 0) is past the file's bytes" yes \
    "$( [ $((0x$av)) -ge $((0x400000 + 0x$fz)) ] && echo yes || echo "no (anchor 0x$av, file end 0x400000 + 0x$fz)")"
rc=0; "$D/cyrld" -o "$D/l/auxn_only" "$D/auxn.o" > "$D/ld3.out" 2>&1 || rc=$?
# Since 6.7.22 every stub carries the set-id start's std-fd check, 128 bytes (src/backend/x86/secure_start.cyr), between
# the anchor stores and the calls: with no anchor it comes first, and the call is byte 129.
check "A5e an anchor-less module links, its stub the std-fd check, then the call: no store" "0 488b0424 e8" \
    "$rc $(stub "$D/l/auxn_only" 4) $(stub "$D/l/auxn_only" 129 | tr -d '\n' | cut -c257-258)"
# A5f: the anchor is LOCAL, so a C host linking a cyrius object by `ld` (cc) may define its own global of
# that name: the link succeeds, the host's value is untouched, and the object's anchor stays 0 (no landing
# stored it: the /proc fallback, as before).
if command -v cc > /dev/null 2>&1; then
    cat > "$D/lc.cyr" <<EOF
object;
$LIBS
fn lc_args_init(): i64 { return args_init(); }
fn lc_argc(): i64 { return argc(); }
fn lc_anchor(): i64 { return _args_sp0; }
EOF
    cat > "$D/lhost.c" <<'EOF'
#include <stdio.h>
long _args_sp0 = 77;
extern void _cyrius_init(void);
extern long lc_args_init(void);
extern long lc_argc(void);
extern long lc_anchor(void);
int main(void) {
    _cyrius_init();
    long r = lc_args_init();
    printf("host=%ld anchor=%ld args_init=%ld argc=%ld\n", _args_sp0, lc_anchor(), r, lc_argc());
    return 0;
}
EOF
    check "A5f the object builds" yes "$(build "$CC" "$D/lc.cyr" "$D/lc.o")"
    mkdir -p "$D/lh"
    rc=0; cc -no-pie -o "$D/lh/h" "$D/lhost.c" "$D/lc.o" > "$D/lcc.out" 2>&1 || rc=$?
    check "A5f cc links it beside a C global named _args_sp0" "0" "$rc$( [ "$rc" = 0 ] || head -c 200 "$D/lcc.out")"
    check "A5f the host's global untouched, the object's anchor 0 (/proc)" "host=77 anchor=0 args_init=9 argc=3" \
        "$(runin "$D/lh" "" ./h x yy)"
else
    skip "A5f — no cc to link the C host"
fi

echo "aarch64 (qemu)"
if command -v qemu-aarch64 > /dev/null 2>&1; then
    rc=0; "$CC" < src/main_aarch64.cyr > "$D/cca" 2> "$D/cca.err" || rc=$?
    chmod +x "$D/cca"
    check "cycc_aarch64 cross-built from src" yes "$( [ "$rc" = 0 ] && [ -s "$D/cca" ] && echo yes || echo "no (rc $rc)")"
    check "A9 the aarch64 cross (an x86_64 Linux program) --version under ulimit -n 3" "cycc_aarch64 $VER" \
        "$(runin "$D" 3 "$D/cca" --version < /dev/null)"
    mkdir -p "$D/a"
    check "nofd builds" yes "$(build "$D/cca" "$D/nofd.cyr" "$D/a/q")"
    check "cmp builds" yes "$(build "$D/cca" "$D/cmp.cyr" "$D/a/p")"
    check "nofd --pie builds" yes "$(build "env CYRIUS_PIE=1 $D/cca" "$D/nofd.cyr" "$D/a/qp")"
    check "A6 every fd used up: argv and getenv from the stack" "args_init=9 argc=3 last=bb ARGVQ=hello" \
        "$(export ARGVQ=hello; runin "$D/a" 64 qemu-aarch64 ./q a bb)"
    check "A6 --pie: the same" "args_init=10 argc=3 last=bb ARGVQ=pie" "$(export ARGVQ=pie; runin "$D/a" 64 qemu-aarch64 ./qp a bb)"
    # A3's whole list of shapes on the aarch64 probe (qemu emulates /proc/self/cmdline from the
    # guest's argv; the environment is qemu's own, passed through).
    CMPTAG=A6; CMPDIR="$D/a"; CMPRUN=qemu-aarch64
    cmprows
    rc=0; "$D/cca" < src/main_aarch64_native.cyr > "$D/ccn" 2> "$D/ccn.err" || rc=$?
    chmod +x "$D/ccn"
    check "the native aarch64 compiler builds (by the cross)" yes "$( [ "$rc" = 0 ] && [ -s "$D/ccn" ] && echo yes || echo "no (rc $rc)")"
    check "nofd builds (native, under qemu)" yes "$(build "qemu-aarch64 $D/ccn" "$D/nofd.cyr" "$D/a/qn")"
    check "A6 the native compiler's probe is byte-identical to the cross's" same \
        "$(cmp -s "$D/a/q" "$D/a/qn" && echo same || echo differ)"
else
    skip "A6 — qemu-aarch64 not found (the x86 rows ran)"
fi

if [ "$fails" -ne 0 ]; then echo "FAIL: $G ($fails row(s))"; exit 1; fi
if [ "$skips" -ne 0 ]; then
    echo "SKIP: $G — some rows could not run (named above); every row that ran passed (exit 77: a SKIP, not a PASS)"
    exit 77
fi
echo "PASS: $G — argv and the environment come from the initial stack on x86_64 and aarch64 Linux (no /proc, no fd: ulimit -n 3, a chroot, a thread, every entry shape, --pie; the CLI's own environment too); a cyrld-linked object; program too (every module's anchor, its own symbol in the .o); a shared; .so or an object; linked by a C host falls back to /proc"
exit 0
