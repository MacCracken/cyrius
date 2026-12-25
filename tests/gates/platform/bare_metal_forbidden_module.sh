#!/bin/sh
# v6.5.24 — bare-metal forbidden-module check (bare-metal arc deliverable #4).
#
# THE ARC'S OWN ACCEPTANCE, unbuilt for ~2 months and briefly lost: "forbidden-module
# check errors clearly when bare-metal code pulls host-OS modules", plus for #7 "a kernel
# object links tls_native freestanding AND passes the forbidden-module check". The v6.3.4
# premise-check found no such check existed; the issue was then bulk-renamed into
# `issues/archived/` on 2026-07-10 with NO resolution banner, for work that was never
# built, and sat in the resolved graveyard while the roadmap still listed it as live.
# Restored 2026-08-11, built here. `issues/README.md` states the principle it violated:
# archiving is how we assert something is DONE.
#
# HOW IT WORKS. A host-OS-only module marks itself with a first-column `#host_only` line;
# the preprocessor records the first such module pulled, and the check fires at the end of
# PARSE_PROG. An ANNOTATION rather than a central deny-list because the fact then lives in
# the module it describes and moves with the file — a central list is the self-drifting
# value shape that bit three separate places this cycle. Unannotated modules stay allowed,
# so the default is unchanged rather than breaking every kernel build.
#
# ⚠ WHY THE CHECK IS NOT AT THE INCLUDE SITE. `PREPROCESS(S)` runs at main.cyr:1189 and
# the CYRIUS_KERNEL env is not read until :1217, so kernel_mode is still 0 while includes
# expand. The first cut checked it there and the gate silently never fired — the same
# always-green shape this file exists to prevent. End-of-PARSE_PROG also catches the
# source `kernel;` directive (axis 3), which is not known until every top-level statement
# is parsed.
#
# 6.7.22 - axis 6 drove build/cyrius, which a checkout need not have: without it the axis printed a note and the
# gate PASSED, green with the rule it exists for removed. It builds the CLI itself, over a staged root whose
# build/cycc is the compiler under test (the CLI prefers ./build/cycc in this repo). And axes 1, 4, 5 and 6, which
# say "still compiles", only looked for the refusal: a compile that failed for another reason, or wrote nothing,
# read as ok. They require the image. CHANGELOG [6.7.22]
#
# 6.8.4 - axis 7: the same answers from the compilers that write aarch64's and riscv64's kernel images. The rule is the
# shared front end's, but each driver reads CYRIUS_KERNEL itself, and only x86's was asked. CHANGELOG [6.8.4]
#
# MUTATION (programs/dev/mutate.cyr runs these): the refusal leaking into host builds; never raised; naming no
# module; every module taken as host-only; lib/fs.cyr unannotated; cbt's prepends blamed on the kernel's author; a driver
# that does not read CYRIUS_KERNEL.
# mutant: leaks_to_host src/frontend/parse/prog.cyr - "if (L64(S + 0x18FCA0) == 1) {\n            _ew(\"error: bare-metal" => "if (1 == 1) {\n            _ew(\"error: bare-metal" -> "axis 1: a HOST build pulling lib/fs.cyr was rejected"
# mutant: never_raised src/frontend/parse/prog.cyr - "    if (_ho == 1) {" => "    if (_ho == 2) {" -> "axis 3: source `kernel;` build pulling #host_only lib/fs.cyr did NOT error"
# mutant: unnamed src/frontend/parse/prog.cyr - "            _ew(&_pp_hostonly_name, _hol);\n" => "" -> "axis 2: errored but did not NAME the offending module"
# mutant: blanket src/frontend/lex/pp/include.cyr PP_IS_HOST_ONLY "    var lim = n;\n" => "    if (n > 0) { return 1; }\n    var lim = n;\n" -> "axis 4: a clean kernel build was rejected"
# mutant: unannotated lib/fs.cyr - "#host_only\n" => "" -> "axis 2: CYRIUS_KERNEL=1 build pulling #host_only lib/fs.cyr did NOT error"
# mutant: prepends_blamed src/frontend/parse/prog.cyr - "    if (_pp_srcline_seen == 1) { _ho = _pp_hostonly_user; }\n" => "" -> "axis 6: a manifest-supplied host-only module failed a kernel build"
# mutant: riscv64_env_unread src/main_riscv64.cyr - "if (_env_var_is_1(\"CYRIUS_KERNEL\") == 1) { S64(S + 0x18FCA0, 1); }\n" => "" -> "axis 7: riscv64: CYRIUS_KERNEL=1"
# mutant: aarch64_env_unread src/main_aarch64.cyr - "if (_env_var_is_1(\"CYRIUS_KERNEL\") == 1) { S64(S + 0x18FCA0, 1); }\n" => "" -> "axis 7: aarch64: CYRIUS_KERNEL=1"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "SKIP: bare_metal_forbidden_module: no compiler at $CC"; exit 77; }
cd "$ROOT"
. "$ROOT/tests/gates/drivers.inc"
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: bare_metal_forbidden_module: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
T="$D/t.cyr"; E="$D/err"; O="$D/out"
fail=0

pull_fs() {
    printf 'include "lib/syscalls.cyr"\ninclude "lib/fs.cyr"\nfn main(): i64 { return 0; }\nvar ec = main();\nsyscall(60, ec);\n' > "$T"
}
no_fs() {
    printf 'include "lib/syscalls.cyr"\nfn main(): i64 { return 0; }\nvar ec = main();\nsyscall(60, ec);\n' > "$T"
}
hit() { grep -c "host-only module" "$E" 2>/dev/null || true; }
# cc <source>: compile to $O; `rc` holds the exit, `why` what is wrong when no image came out.
cc() { rc=0; "$CC" < "$1" > "$O" 2>"$E" || rc=$?; _why; }
kcc() { rc=0; CYRIUS_KERNEL=1 "$CC" < "$1" > "$O" 2>"$E" || rc=$?; _why; }
_why() { why=""; [ "$rc" = 0 ] && [ -s "$O" ] || why="rc $rc, $(wc -c < "$O" | tr -d ' ') bytes: $(grep -m1 '^error' "$E" || true)"; }

# --- axis 1: a HOST build pulling lib/fs.cyr must be completely unaffected ---
# The single most important negative: every ordinary consumer build includes host modules.
pull_fs
cc "$T"
if [ "$(hit)" != "0" ]; then echo "  FAIL axis 1: a HOST build pulling lib/fs.cyr was rejected — the check leaked outside kernel mode"; fail=1
elif [ -n "$why" ]; then echo "  FAIL axis 1: a HOST build pulling lib/fs.cyr does not build ($why)"; fail=1
else echo "  ok axis 1: host build pulling lib/fs.cyr is unaffected"; fi

# --- axis 2: a KERNEL build (the --target=...-bare-metal-elf env path) must ERROR ---
pull_fs
kcc "$T"
if [ "$(hit)" = "0" ]; then echo "  FAIL axis 2: CYRIUS_KERNEL=1 build pulling #host_only lib/fs.cyr did NOT error"; fail=1
else
    # The message must NAME the module, or it is not the "errors clearly" the arc asked for.
    if grep -q "lib/fs.cyr" "$E"; then echo "  ok axis 2: kernel build pulling lib/fs.cyr errors and names the module"
    else echo "  FAIL axis 2: errored but did not NAME the offending module"; fail=1; fi
fi

# --- axis 3: the source `kernel;` directive path must error too (no env set) ---
printf 'kernel;\ninclude "lib/syscalls.cyr"\ninclude "lib/fs.cyr"\nfn main(): i64 { return 0; }\n' > "$T"
cc "$T"
if [ "$(hit)" = "0" ]; then echo "  FAIL axis 3: source \`kernel;\` build pulling #host_only lib/fs.cyr did NOT error (env-only check?)"; fail=1
else echo "  ok axis 3: source \`kernel;\` declaration is caught as well"; fi

# --- axis 4 (POSITIVE, anti-vacuous): a kernel build pulling NO host-only module builds ---
# Axes 2-3 assert failures, so a check that rejected EVERY kernel build would pass them.
no_fs
kcc "$T"
if [ "$(hit)" != "0" ]; then echo "  FAIL axis 4: a clean kernel build was rejected — the check fires on modules that are not #host_only"; fail=1
elif [ -n "$why" ]; then echo "  FAIL axis 4: a clean kernel build does not build ($why)"; fail=1
else echo "  ok axis 4: clean kernel build still compiles (check is not blanket)"; fi

# --- axis 5: the arc's own #7 fixture must PASS the check (its stated acceptance) ---
K=tests/fixtures/freestanding_tls/kernel_link.cyr
[ -f "$K" ] || { echo "FAIL: bare-metal-forbidden-module: $K is missing"; exit 1; }
kcc "$K"
if [ "$(hit)" != "0" ]; then echo "  FAIL axis 5: the freestanding_tls #7 fixture now FAILS the forbidden-module check"; fail=1
elif [ -n "$why" ]; then echo "  FAIL axis 5: the freestanding_tls #7 fixture does not build ($why)"; fail=1
else echo "  ok axis 5: freestanding_tls #7 fixture passes the check (arc acceptance)"; fi

# --- axis 6: a cbt MANIFEST-supplied host-only module must NOT fail a kernel build ---
# ⛔ THE FALSE POSITIVE THIS GATE MISSED FIRST TIME. cbt prepends one `include` per
# `[deps].stdlib` module to EVERY build regardless of target, so this repo's own
# `programs/boot_serial.cyr` — a kernel with NO includes of its own — inherited `lib/fs.cyr`
# from the manifest and the first cut FAILED it. Only check.sh's qemu-boot gate caught it
# ("FAIL: plain kernel build"); left in, every kernel build in every repo whose manifest
# lists a host-only module would break, which makes the feature unusable rather than useful.
# `#@srcline` separates cbt's prepends from the user's file, so attribution is now exact.
# Axes 2-3 above prove the USER-include case still errors, so this is not a silent disarm.
R="$D/root"; mkdir -p "$R/build" "$R/programs" "$D/home"
cp cyrius.cyml VERSION "$R/"; cp -r lib "$R/lib"; cp programs/boot_serial.cyr "$R/programs/"
cp "$CC" "$R/build/cycc" && chmod +x "$R/build/cycc"
# Anti-vacuous: the manifest's own stdlib list must hold an annotated module, or nothing is prepended to blame.
nho=0
for m in $(awk '/^stdlib = \[/ { f = 1; next } f && /^\]/ { exit } f { gsub(/[",]/, " "); print }' cyrius.cyml); do
    if [ -f "lib/$m.cyr" ] && grep '^#host_only$' "lib/$m.cyr" > /dev/null; then nho=$((nho + 1)); fi
done
rc=0; "$CC" < cbt/cyrius.cyr > "$D/cyrius" 2> "$E" || rc=$?
if [ "$rc" != 0 ] || [ ! -s "$D/cyrius" ]; then echo "  FAIL axis 6: cbt/cyrius.cyr does not build (rc $rc)"; fail=1
else
    chmod +x "$D/cyrius"
    rm -f "$O"; rc=0
    ( cd "$R" && CYRIUS_HOME="$D/home" CYRIUS_RESOLVED=1 "$D/cyrius" build programs/boot_serial.cyr "$O" ) > "$E" 2>&1 || rc=$?
    if grep "host-only module" "$E" > /dev/null; then
        echo "  FAIL axis 6: a manifest-supplied host-only module failed a kernel build — cbt's prepends are being blamed on the kernel author"
        fail=1
    elif [ "$nho" -lt 1 ]; then echo "  FAIL axis 6: cyrius.cyml's [deps] stdlib names no #host_only module — this axis has nothing to prepend"; fail=1
    elif [ "$rc" != 0 ] || [ ! -s "$O" ]; then echo "  FAIL axis 6: cyrius build programs/boot_serial.cyr wrote no kernel (rc $rc): $(grep -m1 '^error' "$E" || true)"; fail=1
    else echo "  ok axis 6: $nho manifest-supplied (cbt-prepended) host-only module(s) do not fail a kernel build"
    fi
fi

# --- axis 7: aarch64's and riscv64's kernel images, by the environment and by the source's own line ---
# k7 <row> <source>: refused, with the module's name and no image
k7() {
    rc=0; "$D/$drv7" < "$2" > "$O" 2> "$E" || rc=$?
    if [ "$rc" = 0 ] || [ -s "$O" ] || ! grep "host-only module.*lib/fs\.cyr" "$E" > /dev/null; then
        echo "  FAIL axis 7: $a7: $1 pulling lib/fs.cyr was not refused with the module's name (rc $rc, $(wc -c < "$O" | tr -d ' ') bytes): $(grep -m1 '^error' "$E" || true)"; fail=1
    fi
}
# The x86_64 programs that write another machine's image. cx writes no kernel image, and refuses to by name.
for drv7 in $(drivers host=linux-x86_64 backend!=x86 backend!=cx); do
    a7=$(drv "$drv7" backend)
    if ! drv_cc "$drv7" "$D"; then echo "  FAIL axis 7: $a7: $DRV_WHY"; fail=1; continue; fi
    f7=$fail
    pull_fs
    export CYRIUS_KERNEL=1; k7 "CYRIUS_KERNEL=1" "$T"; unset CYRIUS_KERNEL
    { echo 'kernel;'; cat "$T"; } > "$D/k7.cyr"
    k7 "a source with \`kernel;\`" "$D/k7.cyr"
    rc=0; "$D/$drv7" < "$T" > "$O" 2> "$E" || rc=$?; _why
    if [ -n "$why" ]; then echo "  FAIL axis 7: $a7: a Linux build pulling lib/fs.cyr does not build ($why)"; fail=1; fi
    no_fs
    rc=0; CYRIUS_KERNEL=1 "$D/$drv7" < "$T" > "$O" 2> "$E" || rc=$?; _why
    if [ -n "$why" ]; then echo "  FAIL axis 7: $a7: a clean kernel build does not build ($why)"; fail=1; fi
    [ "$fail" != "$f7" ] || echo "  ok axis 7: $a7: a kernel image refuses lib/fs.cyr by both ways, a clean one and a Linux program build"
done

[ "$fail" -eq 0 ] || { echo "FAIL: bare-metal-forbidden-module"; exit 1; }
echo "PASS: bare-metal-forbidden-module — #host_only modules rejected under CYRIUS_KERNEL and \`kernel;\`, host builds and clean kernel builds unaffected"
