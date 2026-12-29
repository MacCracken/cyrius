#!/bin/sh
# Gate: `cyrius build --agnos` writes a FAE file when it is asked to, and tells the compiler whose it is (cbt/fae.cyr).
#
#   rung     default, `[build] fae`, CYRIUS_FAE, --fae / --no-fae: each beats the one before; --print-config says which
#   head     the project's name and version, with dead code and without; the entry's path as from the root, however it
#            is typed; no manifest: empty
#   other    the key changes nothing of a build for another target; the argument and the variable are refused there by
#            name, and --no-fae beats the variable there too
#   refused  a name or a version too long: named, and the output that stood there is untouched
#   killed   a build stopped while the compiler runs leaves the old output and no file beside it
#   verbs    package takes no key and gives the compiler what the shell has; capacity and lint write no file, whatever the
#            shell says
# What the file is, is agnos_fae_file.sh's (tests/gates/platform/). The CLI on Windows: build_config_windows_arm.sh.
# mutant: key_unread cbt/fae.cyr _cfg_fae_rungs "if (_cfg_mf_bool(_CK_FAE, \"build\", \"fae\") != 0) { return 1; }" => "" -> "rung"
# mutant: no_off cbt/fae.cyr _cfg_fae_rungs "if (off == 1) { _cfg_put(_CK_FAE, 0, _CFG_ARG, \"--no-fae\"); }" => "" -> "rung"
# mutant: elf_not_said cbt/fae.cyr _fae_inject "{ vec_push(inj, \"CYRIUS_FAE=0\"); return 0; }" => "{ return 0; }" -> "rung"
# mutant: shell_name cbt/fae.cyr _fae_inject "    vec_push(inj, _cat2(\"CYRIUS_FAE_NAME=\", nm));\n" => "    if (load8(nm) != 0) { vec_push(inj, _cat2(\"CYRIUS_FAE_NAME=\", nm)); }\n" -> "head"
# mutant: abs_entry cbt/fae.cyr _fae_entry "{ p = p + n + 1; }" => "{ }" -> "head"
# mutant: shell_target_forgotten cbt/fae.cyr _fae_for_agnos "    return streq(v, \"1\");" => "    return 0;" -> "head"
# mutant: off_for_agnos_alone cbt/fae.cyr _fae_inject "if (_cfg_val(_CK_FAE) == 0) {" => "if (_cfg_val(_CK_FAE) == 0 && _fae_for_agnos(targeted) == 1) {" -> "other"
# mutant: long_entry cbt/fae.cyr _fae_entry "p = p + cut;" => "" -> "head"
# mutant: package_stripped cbt/build.cyr _cc_env_is_target "{ return 1 - _agnos_target; }" => "{ return 1; }" -> "verbs"
# mutant: fae_alone cbt/fae.cyr _cfg_fae_rungs "if (on == 1 && _agnos_target == 0) {" => "if (on == 2) {" -> "other"
# mutant: win_inherits cbt/build.cyr _cc_env_is_target "{ return 1 - _agnos_target; }" => "{ return 0; }" -> "other"
# mutant: capacity_judges_the_file cbt/commands/capacity.cyr cmd_capacity "vec_push(inj, \"CYRIUS_FAE=0\");" => "" -> "verbs: capacity of a program"
# mutant: lint_passes_it_on cbt/fae.cyr _fae_inject "if (_cc_syntax_only == 1) { vec_push(inj, \"CYRIUS_FAE=0\"); }" => "" -> "verbs: lint of"
# CHANGELOG [6.8.6]
set -u
unset CYRIUS_POISON CYRIUS_BOUNDS CYRIUS_DCE CYRIUS_PIE CYRIUS_COVERAGE CYRIUS_FAE CYRIUS_FAE_NAME CYRIUS_FAE_RELEASE CYRIUS_TARGET_AGNOS CYRIUS_WX CYRIUS_DUST
R=$(cd "$(dirname "$0")/../../.." && pwd)
. "$R/tests/gates/gate.inc"
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: build_agnos_fae: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
cd "$R" || exit 1
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC="$R/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL build_agnos_fae: no build/cycc"; exit 1; }
[ "$(uname -m)" = x86_64 ] && [ "$(uname -s)" = Linux ] || { echo "SKIP build_agnos_fae: an x86_64 Linux CLI builds for agnos"; exit 77; }
"$CC" < tests/fixtures/fae/fae_ref.cyr > "$T/ref" 2> /dev/null && chmod +x "$T/ref" || { echo "FAIL build_agnos_fae: fae_ref.cyr did not build"; exit 1; }
"$CC" < cbt/cyrius.cyr > "$T/cyrius" 2> /dev/null && chmod +x "$T/cyrius" || { echo "FAIL build_agnos_fae: the CLI did not build"; exit 1; }
mkdir -p "$T/home/bin" "$T/p/src" "$T/p/lib"
cp "$CC" "$T/home/bin/cycc"
cp lib/*.cyr "$T/p/lib/"
cd "$T/p" || exit 1
printf 'fn helper(x): i64 { return x + 1; }\n' > src/util.cyr
entry() { printf 'include "lib/syscalls.cyr"\ninclude "src/util.cyr"\nfn main(): i64 { return helper(2); }\nvar r = main();\nsys_exit(r);\n'; }
entry > src/main.cyr
mf() { printf '[package]\nname = "%s"\nversion = "%s"\n[build]\nentry = "src/main.cyr"\noutput = "app"\n%b' "$1" "$2" "${3:-}" > cyrius.cyml; }
# its exit code is a row's only where a row asks for it
cy() { env HOME="$T/home" CYRIUS_HOME="$T/home" CYRIUS_RESOLVED=1 "$@" > "$T/out" 2>&1; }
C="$T/cyrius"
eq() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 — expected [$2], got [$3]"; fi; }
kind() { case $(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' ') in 46414500) echo fae ;; 7f454c46) echo elf ;; 4d5a*) echo pe ;; *) echo none ;; esac; }
row() {  # label wanted [NAME=value ..] -- args..
    rl=$1; rw=$2; shift 2; re=""
    while [ "$1" != -- ]; do re="$re $1"; shift; done
    shift
    rm -f app; rrc=0
    cy $re "$C" build "$@" || rrc=$?
    rk=$(kind app)
    cy $re "$C" build "$@" --print-config || true
    eq "rung: $rl" "$rw" "$rrc $rk$(awk '$1 == "build.fae" { $1 = ""; $2 = ""; print }' "$T/out" | sed 's/^  */ /')"
}
mf app 1.0
row "the default is an ELF" "0 elf false (default: an agnos program is an ELF)" -- --agnos
row "--fae" "0 fae true (argument: --fae)" -- --agnos --fae
row "CYRIUS_FAE=1" "0 fae true (environment: CYRIUS_FAE)" CYRIUS_FAE=1 -- --agnos
row "--no-fae beats CYRIUS_FAE=1" "0 elf false (argument: --no-fae)" CYRIUS_FAE=1 -- --agnos --no-fae
mf app 1.0 'fae = true\n'
row "the key" "0 fae true (manifest: [build] fae)" -- --agnos
row "CYRIUS_FAE=0 beats the key" "0 elf false (environment: CYRIUS_FAE)" CYRIUS_FAE=0 -- --agnos
row "--no-fae beats the key" "0 elf false (argument: --no-fae)" -- --agnos --no-fae
cy "$C" build --agnos --fae --no-fae || true; eq "rung: both arguments are refused" 1 "$(grep -c '^error: --fae and --no-fae contradict each other' "$T/out")"
cy CYRIUS_FAE=yes "$C" build --agnos || true; eq "rung: CYRIUS_FAE=yes is refused" 1 "$(grep -c '^error: CYRIUS_FAE must be 0 or 1' "$T/out")"

head_of() { dd if="$1" bs=1 skip=160 count=48 2>/dev/null | tr '\0' ' ' | awk '{ print $1 "|" $2 }'; }
files() { "$T/ref" dust "$1" | awk '!s[$5]++ { print $5 }' | grep -v '^lib/' | tr '\n' ' ' | sed 's/ $//'; }
mf hello-agnos 1.4.2-rc.1 'fae = true\n'
for m in --dce --no-dce; do
    rm -f app; cy "$C" build --agnos $m || true
    eq "head: the project's name and version, $m" "ok hello-agnos|1.4.2-rc.1" "$("$T/ref" full app | cut -d' ' -f1) $(head_of app)"
    eq "head: the files, from the root, $m" "src/main.cyr src/util.cyr" "$(files app)"
done
cy "$C" build --agnos || true
cp app a1
cy "$C" build --agnos ./src/main.cyr app || true
eq "head: ./src/main.cyr gives the same file" same "$(cmp -s app a1 && echo same || echo differ)"
cy "$C" build --agnos "$T/p/src/main.cyr" app || true
eq "head: and so does its whole path" same "$(cmp -s app a1 && echo same || echo differ)"
cy CYRIUS_TARGET_AGNOS=1 "$C" build || true
eq "head: and so does a shell that names the target" same "$(cmp -s app a1 && echo same || echo differ)"
echo 2.0.1 > VERSION
mf hello-agnos '${file:VERSION}' 'fae = true\n'
cy "$C" build --agnos || true
eq "head: a version from a file" "hello-agnos|2.0.1" "$(head_of app)"
# The compiler reads a variable of 255 bytes at most. A longer path is handed over as its last part, and the compiler
# finds that in the entry's folder, which it knows.
d=$(printf '%0200d/%0100d' 1 2)
mkdir -p "$d"; entry > "$d/far.cyr"
frc=0; cy "$C" build --agnos "$d/far.cyr" app || frc=$?
eq "head: an entry's path of 309 bytes" "0 $d/far.cyr src/util.cyr" "$frc $(files app)"
rm cyrius.cyml
cy CYRIUS_FAE_NAME=shell CYRIUS_FAE_RELEASE=9 "$C" build --agnos --fae src/main.cyr app || true
eq "head: no manifest, no name, whatever the shell has" "fae |" "$(kind app) $(head_of app)"

mf app 1.0 'fae = true\n'
rm -f app; cy "$C" build || true; eq "other: the key, a Linux build" elf "$(kind app)"
rm -f app; cy "$C" build --win || true; eq "other: the key, --win" pe "$(kind app)"
rm -f app; cy CYRIUS_FAE=1 "$C" build --win || true; eq "other: CYRIUS_FAE=1 in the shell, --win" pe "$(kind app)"
rm -f app; cy CYRIUS_FAE=1 "$C" build --no-fae || true; eq "other: --no-fae beats CYRIUS_FAE=1, a Linux build" elf "$(kind app)"
rm -f app; cy "$C" build --fae || true; eq "other: --fae without --agnos" "1 none" "$(grep -c '^error: --fae needs --agnos' "$T/out") $(kind app)"
rm -f app; cy CYRIUS_FAE=1 "$C" build || true; eq "other: CYRIUS_FAE=1, a Linux build" "1 none" "$(grep -c "error: CYRIUS_FAE=1 writes agnos's own format" "$T/out") $(kind app)"

cp a1 app
mf a-name-of-more-than-thirty-one-bytes 1.0 'fae = true\n'
frc=0; cy "$C" build --agnos || frc=$?
eq "refused: a name of 36 bytes, and the old output stands" "1 1 same" "$frc $(grep -c "error: the project's name is 36 bytes long" "$T/out") $(cmp -s app a1 && echo same || echo gone)"
mf app 1.4.2-alpha.20261228 'fae = true\n'
frc=0; cy "$C" build --agnos || frc=$?
eq "refused: a version of 20 bytes" "1 1 same" "$frc $(grep -c "error: the project's version is 20 bytes long" "$T/out") $(cmp -s app a1 && echo same || echo gone)"

# A compiler that has written half of its output when the CLI is stopped.
mf app 1.0 'fae = true\n'
mv "$T/home/bin/cycc" "$T/home/bin/real"
printf '#!/bin/sh\ncase "$*" in *--version*) exec "%s" "$@" ;; esac\nhead -c 5000 "%s"\n: > "%s"\nexec sleep 20\n' "$T/home/bin/real" "$T/p/a1" "$T/half" > "$T/home/bin/cycc"
chmod +x "$T/home/bin/cycc"
env HOME="$T/home" CYRIUS_HOME="$T/home" CYRIUS_RESOLVED=1 "$C" build --agnos > "$T/out" 2>&1 &
kp=$!
i=0; while [ ! -e "$T/half" ] && [ $i -lt 100 ]; do sleep 0.05; i=$((i + 1)); done
kill -TERM $kp 2>/dev/null || true; wait $kp 2>/dev/null || true
eq "killed: the old output stands, and nothing lies beside it" "half same 0" "$([ -e "$T/half" ] && echo half) $(cmp -s app a1 && echo same || echo gone) $(ls -A | grep -c '^app\.tmp' || true)"
mv "$T/home/bin/real" "$T/home/bin/cycc"

rm -f app; cy "$C" package --agnos || true; eq "verbs: package takes no key (it is ark's)" elf "$(kind app)"
rm -f app; cy CYRIUS_FAE=1 "$C" package --agnos || true; eq "verbs: package, CYRIUS_FAE=1 in the shell" fae "$(kind app)"
crc=0; cy "$C" capacity --agnos src/main.cyr || crc=$?; grep '[0-9]' "$T/out" > "$T/cap" || true
frc=0; cy CYRIUS_FAE=1 "$C" capacity --agnos src/main.cyr || frc=$?; grep '[0-9]' "$T/out" > "$T/capf" || true
eq "verbs: capacity --agnos measures the same with CYRIUS_FAE=1" "0 0 same" "$crc $frc $([ -s "$T/cap" ] && cmp -s "$T/cap" "$T/capf" && echo same || echo differ)"

# A FAE file has a size limit, and capacity counts a program with its dead code: the meter is no file.
printf 'include "lib/syscalls.cyr"\nvar big: u8[16800000] = { 1 };\nfn dead(): i64 { return big[3]; }\nfn main(): i64 { return 5; }\nvar r = main();\nsys_exit(r);\n' > src/big.cyr
crc=0; cy CYRIUS_FAE=1 "$C" build --agnos src/big.cyr app || crc=$?; frc=0; rk=$(kind app)
cy CYRIUS_FAE=1 "$C" capacity --agnos src/big.cyr || frc=$?
eq "verbs: capacity of a program that only its dead code makes too large for a FAE file" "0 fae 0 1" "$crc $rk $frc $(grep -c '^ *code_size' "$T/out" || true)"
( cd "$R" && "$CC" < programs/cyrlint.cyr ) > "$T/home/bin/cyrlint" 2> /dev/null && chmod +x "$T/home/bin/cyrlint" || bad "verbs: cyrlint did not build"
frc=0; cy CYRIUS_FAE=1 "$C" lint src/util.cyr || frc=$?
eq "verbs: lint of a good file with CYRIUS_FAE=1 in the shell" "0 0" "$frc $(grep -c 'does not parse' "$T/out" || true)"

[ "$GATE_ROWS" -ge 33 ] || bad "only $GATE_ROWS rows were green"
if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL build_agnos_fae: $GATE_FAILS row(s)"; exit 1; fi
echo "PASS build_agnos_fae: $GATE_ROWS rows"
