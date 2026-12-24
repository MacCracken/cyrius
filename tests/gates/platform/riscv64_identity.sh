#!/bin/sh
# riscv64_identity.sh — 6.8.1
#
# THE RISCV64 COMPILER IS WHAT IT SAYS, AND AN EMITTER THAT WRITES NOTHING HAS A REASON.
#
# WHY. Shared code calls some 200 emitters of src/backend/riscv64/. One that is missing does not build; one that is
# `return 0` builds, and drops its instruction out of a program that then runs. So each of those is held to a list here.
#
# Rows:
#   image     the ELF header a loader decides by (executable, machine 243, e_flags 4: the double-float ABI and no
#             compressed code), one R+X and one RW segment, and the program's own exit value, write and exit numbers:
#             x86_64's under 1000, riscv64's own from 1000 on
#   builds    cycc compiles src/main_riscv64.cyr without a word: no undefined, no duplicate function
#   words     each instruction written as a number (`EW(S, 0x..);   # <assembly>`) is what llvm-mc makes of its comment;
#             syscalls.cyr's are run instead, every row of them, by riscv64_syscall_routes.sh
#   nothing   an emitter that writes nothing and says nothing (`{ return 0; }`) is one of the list below, each with why;
#             one behind a question this backend answers no stops the compiler, and names itself and not a neighbour
#
# mutant: wrong_flags src/backend/riscv64/fixup.cyr EMITELF "S64(O + 48, 0x0038004000000004);" => "S64(O + 48, 0x0038004000000005);" -> "image: e_flags"
# mutant: wrong_word src/backend/riscv64/emit.cyr ESECURE_STD_FDS "EW(S, 0x02051863);   # bnez a0, next" => "EW(S, 0x02050863);   # bnez a0, next" -> "words: src/backend/riscv64/emit.cyr ESECURE_STD_FDS: word 31 is 0x02050863"
# mutant: silent_emitter src/backend/riscv64/emit.cyr - "{ return _rv_declined(\"ESWITCH_DISPATCH_TABLE\"); }" => "{ return 0; }" -> "nothing: ESWITCH_DISPATCH_TABLE writes nothing"
# mutant: emitter_missing src/backend/riscv64/float.cyr - "fn EF64_NEG(S): i64 {" => "fn EF64_NEGATE(S): i64 {" -> "builds: src/main_riscv64.cyr: rc 1"
# mutant: names_a_neighbour src/backend/riscv64/emit.cyr - "{ return _rv_declined(\"EFREG_SAVES\"); }" => "{ return _rv_declined(\"EFREG_PATCH\"); }" -> "nothing: EFREG_SAVES calls itself EFREG_PATCH"
# CHANGELOG [6.8.1] [6.8.2]
#
# Exit 77 = could not run (no llvm-mc, no qemu-riscv64), named.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=riscv64_identity
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_WX
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
B=src/backend/riscv64
SKIPS=
skip() { SKIPS="$SKIPS $1"; echo "  SKIP: $2"; }

# ── builds ───────────────────────────────────────────────────────────────────────────────────
rc=0; "$CC" < src/main_riscv64.cyr > "$T/cc" 2> "$T/cc.err" || rc=$?
grep -v '^note: ' "$T/cc.err" > "$T/cc.say" || true
if [ "$rc" = 0 ] && [ -s "$T/cc" ] && [ ! -s "$T/cc.say" ]; then ok "builds: src/main_riscv64.cyr, no warning"
else bad "builds: src/main_riscv64.cyr: rc $rc, $(wc -c < "$T/cc" | tr -d ' ') bytes: $(head -1 "$T/cc.say")"; fi
chmod +x "$T/cc"

# ── image ────────────────────────────────────────────────────────────────────────────────────
printf 'var msg = "hi";\nsyscall(1, 1, msg, 2);\nsyscall(1064, 1, msg, 2);\nsyscall(1094, 42);\n' > "$T/p.cyr"
rc=0; "$T/cc" < "$T/p.cyr" > "$T/p" 2> "$T/p.err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/p" ] && ok "image: two writes and an exit compile" || bad "image: rc $rc: $(grep -m1 '^error' "$T/p.err" || true)"
u() { od -An -v -tu"$2" -j"$1" -N"$2" "$T/p" | tr -d ' '; }   # u <offset> <size>
is() {   # is <what> <offset> <size> <want>
    v=$(u "$2" "$3")
    [ "$v" = "$4" ] && ok "image: $1 $v" || bad "image: $1 is $v, want $4"
}
is "e_type" 16 2 2
is "e_machine" 18 2 243
is "e_flags" 48 4 4
is "e_phnum" 56 2 2
is "the code segment's flags (R+X)" 68 4 5
is "the data segment's flags (RW)" 124 4 6
if command -v qemu-riscv64 > /dev/null 2>&1; then
    chmod +x "$T/p"
    rc=0; timeout 60 qemu-riscv64 "$T/p" > "$T/p.out" 2>&1 || rc=$?
    [ "$rc $(cat "$T/p.out")" = "42 hihi" ] && ok "image: it writes by 1 and by 1064, and exits 42 by 1094" \
        || bad "image: it ran to exit $rc, output '$(head -c 80 "$T/p.out")', want 42 and 'hihi'"
else
    skip qemu-riscv64 "image: no qemu-riscv64, so the program was not run"
fi

# ── words ────────────────────────────────────────────────────────────────────────────────────
# One line for each number: <file> <fn> <word> <assembly, its label first>; what follows two spaces is a remark.
W=$(ls $B/*.cyr | grep -v '/syscalls.cyr$')
awk '/^fn / { f = $2; sub(/\(.*/, "", f) }
     /^ *EW\(S, 0x[0-9A-Fa-f]+\);   # / {
        w = $0; sub(/^ *EW\(S, 0x/, "", w); sub(/\).*/, "", w)
        a = $0; sub(/^[^#]*# /, "", a); sub(/   *.*/, "", a)
        print FILENAME, f, w, a }' $W > "$T/words"
NW=$(wc -l < "$T/words" | tr -d ' ')
BARE=$(grep -nE '^ *EW\(S, 0x[0-9A-Fa-f]+\);' $W | grep -vcE '0x[0-9A-Fa-f]+\);   # ' || true)
[ "$NW" -ge 40 ] && [ "$BARE" = 0 ] && ok "words: $NW numbers read, each with its assembly" \
    || bad "words: $NW numbers with their assembly (floor 40), $BARE without"
if command -v llvm-mc > /dev/null 2>&1; then
    r0=$GATE_FAILS
    cut -d' ' -f1,2 "$T/words" | sort -u > "$T/fns"
    while read -r file fn; do
        grep "^$file $fn " "$T/words" | cut -d' ' -f3 | tr 'a-f' 'A-F' > "$T/want"
        { echo '.option norelax'; grep "^$file $fn " "$T/words" | cut -d' ' -f4-; } > "$T/fn.s"
        rc=0; llvm-mc -triple=riscv64 -mattr=+m,+a,+f,+d -filetype=obj -o "$T/fn.o" "$T/fn.s" 2> "$T/mc.err" || rc=$?
        [ "$rc" = 0 ] || { bad "words: $file $fn: llvm-mc refuses its assembly: $(head -1 "$T/mc.err")"; continue; }
        # .text of the object, by its section header: name offsets are llvm's, the type and flags are not
        llvm-objcopy -O binary --only-section=.text "$T/fn.o" "$T/fn.bin" 2> "$T/mc.err" \
            || { bad "words: $file $fn: llvm-objcopy: $(head -1 "$T/mc.err")"; continue; }
        od -An -v -tx4 -w4 "$T/fn.bin" | tr -d ' ' | tr 'a-f' 'A-F' > "$T/got"
        n=$(awk 'NR == FNR { w[NR] = $1; m = NR; next } $1 != w[FNR] { print FNR, w[FNR], $1; x = 1; exit }
                 END { if (!x && FNR != m) print FNR + 1, "-", "-" }' "$T/want" "$T/got")
        if [ -n "$n" ]; then
            # shellcheck disable=SC2086
            set -- $n
            bad "words: $file $fn: word $1 is 0x$2, and its assembly '$(sed -n "$(($1 + 1))p" "$T/fn.s")' is 0x$3"
        fi
    done < "$T/fns"
    [ "$GATE_FAILS" = "$r0" ] && ok "words: the same $NW from llvm-mc, in $(wc -l < "$T/fns" | tr -d ' ') functions"
else
    skip llvm-mc "words: no llvm-mc, so no number was compared with its assembly"
fi

# ── nothing ──────────────────────────────────────────────────────────────────────────────────
cat > "$T/may" <<'LIST'
_backend_elf_mode     no kernel;, shared; or object; writer: refused by name
_SYSX_MEANT           a number under 1000 is translated, so no raw number is some other call here
_SYSX_USE             the same
_SYSX_ACTUALLY        the same
EMOVQ_X0_A            a float is a bit pattern in a0
EMOVQ_A_X0            the same
EREGALLOC_SAVE        no register allocation
EREGALLOC_RESTORE     the same
EFREG_NREG            no float register given out
EFREG_CALLEE_SAVED    the same
EFREG_VEC             the same
RA_SCAN_LOOPS         -1: nothing scanned
EFREG_SCAN            -1: nothing scanned
LIST
# A function whose code is one constant return, on one line or on three.
awk 'function done_() { if (n == 1 && b ~ /^return (0|0 - 1|1);$/) print f; f = "" }
     { l = $0; sub(/ *#.*/, "", l) }
     l ~ /^fn / {
        f = l; sub(/^fn /, "", f); sub(/\(.*/, "", f); n = 0; b = ""
        if (l ~ /\{.*\}$/) { b = l; sub(/^[^{]*\{ */, "", b); sub(/ *\}$/, "", b); n = 1; done_() }
        next }
     f == "" { next }
     l ~ /^\}/ { done_(); next }
     l !~ /^ *$/ { n++; b = l; sub(/^ */, "", b) }' $B/*.cyr > "$T/none"
r0=$GATE_FAILS
NN=$(wc -l < "$T/none" | tr -d ' ')
while read -r f; do grep -q "^$f " "$T/may" || bad "nothing: $f writes nothing and says nothing (list it here with its reason, or call _rv_declined)"; done < "$T/none"
while read -r f _; do grep -qx "$f" "$T/none" || bad "nothing: $f is listed as writing nothing, and it is not so any more"; done < "$T/may"
sed -n 's/^fn \([A-Za-z0-9_]*\)(.*_rv_declined("\([A-Za-z0-9_]*\)").*/\1 \2/p' $B/*.cyr > "$T/self"
NS=$(wc -l < "$T/self" | tr -d ' ')
while read -r f s; do [ "$f" = "$s" ] || bad "nothing: $f calls itself $s"; done < "$T/self"
[ "$NS" -ge 8 ] || bad "nothing: only $NS functions that name themselves were read (floor 8)"
[ "$GATE_FAILS" = "$r0" ] && ok "nothing: $NN functions write nothing, each with its reason; the $NS that are declined name themselves"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $G: not found:$SKIPS; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: a riscv64 ELF that runs, $NW instruction words as assembled, and no emitter that writes nothing without a reason"
exit 0
