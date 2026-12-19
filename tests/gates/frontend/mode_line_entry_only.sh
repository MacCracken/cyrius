#!/bin/sh
# Gate: `kernel;`, `shared;` and `object;` are the build's ENTRY FILE's lines. In an included file or a `[build]
# modules` file each is refused by name, on every target, and sets nothing.
#
# THE DEFECT (docs/development/issues/archived/2026-12-09-an-included-files-kernel-shared-or-object-switches-the-build-output.md,
# bhava). The front end took the output mode from whichever file said it: a dependency's bundle holding `shared;` turned
# the program that included it into a shared object (`kernel;` an i386 multiboot image, `object;` a relocatable), the
# build printed OK at exit 0 and nothing named the file. The rule is `#bounds`'s (the guide, § Kernel Mode): it switches
# the whole program, so a library must not be able to. Agent default a11, 6.7.22.
#
# ROWS
#   R  an included file's line, per mode and per target (x86_64, aarch64, x86_64 and arm64 Mach-O, PE, cx): exit 1, one
#      error, at the line, naming the mode. On aarch64 / PE / cx `shared;` and `object;` were refused too, naming no file
#   N  in a file an included file includes; after a declaration; the next declaration's own error still reported
#   E  the controls: the entry's own line on line 1, below an include, below a top-level var, and below a `[deps]`
#      prelude's include-once skips gives the image it gave (its type is read), on x86_64 and aarch64
#   P  through `cyrius build`: a path dep's bundle, and the first `[deps]` module of a project with a version (it read as
#      the entry until the file marker's fix); a `[build] modules` file; the entry's own `shared;` beside a module
#
# mutant: mode_from_any_file src/frontend/parse/fn/def.cyr _tl_kmode "if (_fm_file(S, GTLINE(S, GTI(S))) != 0) {" => "if (0 == 1) {" -> "R x86_64 shared"
# mutant: mode_by_file_id src/frontend/parse/fn/def.cyr _tl_kmode "if (_fm_file(S, GTLINE(S, GTI(S))) != 0) {" => "if (FM_FILEID(S, GTLINE(S, GTI(S))) != 0) {" -> "E x86_64 kernel on line 1"
# mutant: object_by_target src/frontend/parse/fn/def.cyr _tl_objk "if (_fm_file(S, GTLINE(S, GTI(S))) != 0) { return 1; }" => "" -> "R aarch64 object"
# mutant: mode_holds_latch src/frontend/parse/fn/def.cyr _tl_kmode "if (p0 == 0) { _panic = 0; }" => "" -> "N the next declaration's own error"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: mode_line_entry_only: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: mode_line_entry_only: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mode_line_entry_only: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
. "$ROOT/tests/gates/gate.inc"

ln -s "$CC" "$T/cc_x86_64"
for f in aarch64:main_aarch64 pe:main_win cx:main_cx; do
    if "$CC" < "src/${f#*:}.cyr" > "$T/cc_${f%%:*}" 2> "$T/b.err" && [ -s "$T/cc_${f%%:*}" ]; then chmod +x "$T/cc_${f%%:*}"
    else bad "src/${f#*:}.cyr does not build: $(grep -m1 error "$T/b.err")"; fi
done
# the two Mach-O outputs, as a cross build writes them (the Mach-O hosted compilers run only there)
printf '#!/bin/sh\nCYRIUS_MACHO=1 exec "%s"\n' "$T/cc_x86_64" > "$T/cc_macho_x86"
printf '#!/bin/sh\nCYRIUS_MACHO_ARM=1 exec "%s"\n' "$T/cc_aarch64" > "$T/cc_macho_arm64"
chmod +x "$T/cc_macho_x86" "$T/cc_macho_arm64"

# kind <file>: what the output is, from its header: elf32 exec / elf64 exec, shared, relocatable (e_type), else "other"
kind() {
    k=$(od -An -tu1 -N18 "$1" | tr -s ' \n' ' ')
    set -- $k
    [ $# = 18 ] && [ "$1 $2 $3 $4" = "127 69 76 70" ] || { echo other; return; }
    case "${17}" in 1) ty=relocatable ;; 2) ty=exec ;; 3) ty=shared ;; *) ty="type ${17}" ;; esac
    case "$5" in 1) echo "elf32 $ty" ;; *) echo "elf64 $ty" ;; esac
}
MSG="must sit in the build's entry file - it switches the whole program's output"
# refused <row> <target> <source> <the error line's head, up to the mode>: exit 1, that error, and no other
refused() {
    rc=0; ( cd "$T" && "$T/cc_$2" < "$3" > o.bin 2> o.err ) || rc=$?
    n=$(grep -c '^error' "$T/o.err" || true)
    if [ "$rc" = 1 ] && [ "$n" = 1 ] && grep -qF "$4 $MSG" "$T/o.err"; then ok "$1"
    else bad "$1: rc $rc, $n error line(s), $(kind "$T/o.bin"): $(grep -m1 '^error' "$T/o.err")"; fi
}
# builds <row> <target> <source> <kind>
builds() {
    rc=0; ( cd "$T" && "$T/cc_$2" < "$3" > o.bin 2> o.err ) || rc=$?
    if [ "$rc" = 0 ] && [ "$(kind "$T/o.bin")" = "$4" ]; then ok "$1"
    else bad "$1: rc $rc, $(kind "$T/o.bin"), want $4: $(grep -m1 '^error' "$T/o.err")"; fi
}

for m in kernel shared object; do
    printf '%s;\nfn dep_f(): i64 { return 1; }\n' "$m" > "$T/dep_$m.cyr"
    printf 'include "dep_%s.cyr"\nsyscall(60, 7);\n' "$m" > "$T/m_$m.cyr"
    for t in x86_64 aarch64 macho_x86 macho_arm64 pe cx; do
        refused "R $t $m" "$t" "m_$m.cyr" "error:dep_$m.cyr:1:1: \`$m;\`"
    done
done

printf 'fn mid_f(): i64 { return 2; }\ninclude "dep_shared.cyr"\n' > "$T/mid.cyr"
printf 'include "mid.cyr"\nsyscall(60, 7);\n' > "$T/n1.cyr"
refused "N in a file an included file includes" x86_64 n1.cyr 'error:dep_shared.cyr:1:1: `shared;`'
printf 'var d = 1;\nstruct Q { a; }\n  object;\n' > "$T/dep_low.cyr"
printf 'var t = 2;\ninclude "dep_low.cyr"\nsyscall(60, 7);\n' > "$T/n2.cyr"
refused "N after a declaration" x86_64 n2.cyr 'error:dep_low.cyr:3:3: `object;`'
# a struct's error: pass 1 alone reports it, so a latch held past the mode line would lose it
printf 'kernel;\nstruct Q { a: Foo; }\n' > "$T/dep_two.cyr"
printf 'include "dep_two.cyr"\nsyscall(60, 7);\n' > "$T/n3.cyr"
( cd "$T" && "$CC" < n3.cyr > o.bin 2> o.err ) || true   # refused; the rows read o.err
if [ "$(grep -c '^error:dep_two.cyr:[12]:' "$T/o.err" || true)" = 2 ]; then ok "N the next declaration's own error"
else bad "N the next declaration's own error: $(grep '^error' "$T/o.err" | tr '\n' '|')"; fi

printf 'fn plain_f(): i64 { return 1; }\n' > "$T/plain.cyr"
for m in "kernel:elf32 exec" "shared:elf64 shared" "object:elf64 relocatable"; do
    w=${m%%:*}; k=${m#*:}
    printf '%s;\nsyscall(60, 7);\n' "$w" > "$T/e1.cyr"
    printf 'include "plain.cyr"\n%s;\nsyscall(60, 7);\n' "$w" > "$T/e2.cyr"
    printf 'var t = 1;\n%s;\nsyscall(60, 7);\n' "$w" > "$T/e3.cyr"
    printf '#@incdir src\n#@pkgver 0.1.0\ninclude "plain.cyr"\ninclude "plain.cyr"\n#@srcline\n%s;\nsyscall(60, 7);\n' "$w" > "$T/e4.cyr"
    builds "E x86_64 $w on line 1" x86_64 e1.cyr "$k"
    builds "E x86_64 $w below an include" x86_64 e2.cyr "$k"
    builds "E x86_64 $w below a var" x86_64 e3.cyr "$k"
    builds "E x86_64 $w below a cbt prelude" x86_64 e4.cyr "$k"
done
printf 'include "plain.cyr"\nkernel;\nsyscall(60, 7);\n' > "$T/e5.cyr"
builds "E aarch64 kernel below an include" aarch64 e5.cyr "elf64 exec"

# ── P: through `cyrius build`, with a compiler store of this compiler's own ──────────────────────
"$CC" < cbt/cyrius.cyr > "$T/cyrius" 2> "$T/b.err" || bad "P cbt/cyrius.cyr does not build: $(grep -m1 error "$T/b.err")"
chmod +x "$T/cyrius"
mkdir -p "$T/home/bin" "$T/h" "$T/dd/dist" "$T/app/src"
ln -s "$CC" "$T/home/bin/cycc"
printf 'shared;\nfn dd_f(): i64 { return 1; }\n' > "$T/dd/dist/dd.cyr"
printf 'shared;\nfn bm_f(): i64 { return 1; }\n' > "$T/app/src/bm.cyr"
printf 'fn gm_f(): i64 { return 1; }\n' > "$T/app/src/gm.cyr"
printf 'syscall(60, 7);\n' > "$T/app/src/none.cyr"
printf 'include "lib/dd.cyr"\nsyscall(60, 7);\n' > "$T/app/src/inc.cyr"
printf 'shared;\nfn e_f(): i64 { return gm_f(); }\n' > "$T/app/src/own.cyr"
# proj <entry> <manifest lines after [build]'s entry / output>: cyrius build; sets RC and OUT
proj() {
    printf '[package]\nname = "app"\nversion = "0.0.1"\n\n[build]\nentry = "src/%s"\noutput = "build/app"\n%b' "$1" "$2" > "$T/app/cyrius.cyml"
    rm -rf "$T/app/build"
    RC=0
    ( cd "$T/app" && env -u CYRIUS_DCE -u CYRIUS_DEFINES HOME="$T/h" CYRIUS_HOME="$T/home" CYRIUS_RESOLVED=1 "$T/cyrius" build ) > "$T/o.err" 2>&1 || RC=$?
    OUT="no output"; if [ -s "$T/app/build/app" ]; then OUT=$(kind "$T/app/build/app"); fi
}
named() {   # named <row> <the error line's head>
    if [ "$RC" != 0 ] && [ "$OUT" = "no output" ] && grep -qF "$2 $MSG" "$T/o.err"; then ok "$1"
    else bad "$1: rc $RC, $OUT: $(grep -m1 error "$T/o.err")"; fi
}
DD='\n[deps.dd]\npath = "../dd"\nmodules = ["dist/dd.cyr"]\n'
proj inc.cyr "$DD"
named "P a path dep's bundle, included by the entry" 'error:lib/dd.cyr:1:1: `shared;`'
proj none.cyr 'modules = ["src/bm.cyr"]\n'
named "P a [build] modules file" 'error:src/bm.cyr:1:1: `shared;`'
proj own.cyr 'modules = ["src/gm.cyr"]\n'
if [ "$RC" = 0 ] && [ "$OUT" = "elf64 shared" ]; then ok "P the entry's own shared;, beside a module"
else bad "P the entry's own shared;, beside a module: rc $RC, $OUT: $(grep -m1 error "$T/o.err")"; fi

[ "$GATE_ROWS" -ge 37 ] || [ "$GATE_FAILS" -gt 0 ] || bad "only $GATE_ROWS rows ran, want 37"
if [ "$GATE_FAILS" = 0 ]; then echo "PASS: mode_line_entry_only — $GATE_ROWS rows: an included file's or a module's kernel; / shared; / object; is refused by name on six targets, the entry's own builds"; exit 0; fi
echo "FAIL: mode_line_entry_only — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows failed"
exit 1
