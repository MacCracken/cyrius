#!/bin/sh
# riscv64_identity.sh — 6.8.1
#
# THE RISCV64 COMPILER IS WHAT IT SAYS, AND WHAT IT CANNOT WRITE YET IT REFUSES BY NAME.
#
# WHY. src/backend/riscv64/ is written emitter by emitter, and shared code calls some 200 of them. One that is missing
# does not build; one that is `return 0` builds, and drops its instruction out of a program that then runs. So the
# third way is held here: an emitter with no code yet stops the compile, exit 1, no image, and says which it is.
#
# Rows:
#   image     the ELF header a loader decides by (executable, machine 243, e_flags 4: the double-float ABI and no
#             compressed code), one R+X and one RW segment, and the program's own exit value, write and exit numbers:
#             x86_64's under 1000, riscv64's own from 1000 on
#   builds    cycc compiles src/main_riscv64.cyr without a word: no undefined, no duplicate function
#   words     each instruction written as a number (`EW(S, 0x..);   # <assembly>`) is what llvm-mc makes of its comment;
#             syscalls.cyr's are run instead, every row of them, by riscv64_syscall_routes.sh
#   nothing   an emitter that writes nothing and says nothing (`{ return 0; }`) is one of the list below, each with why;
#             one that is not written, or that this backend declines, names itself and not a neighbour
#   named     a compiler with one emitter taken away: a program that needs it more than once is refused once, at the first use,
#             with no image; a program with an error of its own prints that alone; --syntax-only asks about the source,
#             so it says nothing; a program that does not need it still compiles, and so does one that names it only
#             in a fn nothing calls, or in code that is taken back, whatever is written there after it (--allow-undef's trap
#             for an undefined fn, a block's own zero bytes); called from live code that fn is refused, and the use named
#             is the first one that can be reached
#
# mutant: wrong_flags src/backend/riscv64/fixup.cyr EMITELF "S64(O + 48, 0x0038004000000004);" => "S64(O + 48, 0x0038004000000005);" -> "image: e_flags"
# mutant: wrong_word src/backend/riscv64/emit.cyr ESECURE_STD_FDS "EW(S, 0x02051863);   # bnez a0, next" => "EW(S, 0x02050863);   # bnez a0, next" -> "words: src/backend/riscv64/emit.cyr ESECURE_STD_FDS: word 31 is 0x02050863"
# mutant: silent_emitter src/backend/riscv64/emit.cyr - "{ return _rv_declined(\"ESWITCH_DISPATCH_TABLE\"); }" => "{ return 0; }" -> "nothing: ESWITCH_DISPATCH_TABLE writes nothing"
# mutant: names_a_neighbour src/backend/riscv64/emit.cyr - "{ return _rv_declined(\"EFREG_SAVES\"); }" => "{ return _rv_declined(\"EFREG_PATCH\"); }" -> "nothing: EFREG_SAVES calls itself EFREG_PATCH"
# mutant: said_and_passed src/backend/riscv64/emit.cyr _rv_unwritten_say "    if (_rv_uw_need == 1 && _syntax_only == 0) { _had_error = 1; }\n" => "" -> "named: rc 0"
# mutant: said_twice src/backend/riscv64/emit.cyr _rv_unwritten_say " && _rv_uw_seen(said, name) == 0" => "" -> "errors for several uses of one emitter"
# mutant: beside_the_errors src/backend/riscv64/emit.cyr _rv_unwritten_say "if (_had_error == 0 && _syntax_only == 0)" => "if (_syntax_only == 0)" -> "named: a program with an error of its own"
# mutant: under_syntax_only src/backend/riscv64/emit.cyr _rv_unwritten_say "if (_had_error == 0 && _syntax_only == 0)" => "if (_had_error == 0)" -> "named: --syntax-only"
# mutant: dead_use_refused src/backend/riscv64/emit.cyr _rv_uw_live "    return 0;\n}" => "    return 1;\n}" -> "named: a use in a fn nothing calls"
# mutant: live_use_passed src/backend/riscv64/emit.cyr _rv_uw_live "!= 0) { return 1; }" => "!= 0) { return 0; }" -> "named: a use in a fn live code calls"
# mutant: taken_back_refused src/backend/riscv64/emit.cyr _rv_uw_settle "at + 4 > GCP(S) || load32(_codebuf_base + at) != 0" => "at + 4 > GCP(S)" -> "named: a use that is taken back"
# mutant: judged_after_the_patch src/backend/riscv64/fixup.cyr FIXUP "    _rv_uw_settle(S);\n    _rv_patch_fns(S, fcnt_pre);\n" => "    _rv_patch_fns(S, fcnt_pre);\n    _rv_uw_settle(S);\n" -> "named: a use that is taken back, and the call of an undefined fn there"
# mutant: zeros_of_a_block src/backend/riscv64/emit.cyr EB "    if (cp <= _rv_uw_at) { _rv_uw_back(cp); }\n" => "" -> "named: a use that is taken back, and a block's own zero bytes there"
# CHANGELOG [6.8.1]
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
while read -r f; do grep -q "^$f " "$T/may" || bad "nothing: $f writes nothing and says nothing (call _rv_unwritten, or list it here with its reason)"; done < "$T/none"
while read -r f _; do grep -qx "$f" "$T/none" || bad "nothing: $f is listed as writing nothing, and it is not so any more"; done < "$T/may"
sed -n 's/^fn \([A-Za-z0-9_]*\)(.*_rv_\(unwritten(S, \|declined(\)"\([A-Za-z0-9_]*\)").*/\1 \3/p' $B/*.cyr > "$T/self"
NS=$(wc -l < "$T/self" | tr -d ' ')
while read -r f s; do [ "$f" = "$s" ] || bad "nothing: $f calls itself $s"; done < "$T/self"
[ "$NS" -ge 8 ] || bad "nothing: only $NS functions that name themselves were read (floor 8)"
[ "$GATE_FAILS" = "$r0" ] && ok "nothing: $NN functions write nothing, each with its reason; $NS that are not written or declined name themselves"

# ── named ────────────────────────────────────────────────────────────────────────────────────
# EVLOAD taken away in a copy: the row must not depend on which emitters are still to be written.
mkdir "$T/t" && cp -R src "$T/t/src" && ln -s "$ROOT/lib" "$T/t/lib" || { echo "FAIL: $G: cannot copy src/"; exit 1; }
sed 's/^fn EVLOAD(S, idx): i64 {.*/fn EVLOAD(S, idx): i64 { return _rv_unwritten(S, "EVLOAD"); }/' $B/emit.cyr > "$T/t/$B/emit.cyr"
[ "$(diff $B/emit.cyr "$T/t/$B/emit.cyr" | grep -c '^>' || true)" = 1 ] || bad "named: EVLOAD was not taken away (its definition is no longer one line of emit.cyr)"
rc=0; ( cd "$T/t" && "$CC" < src/main_riscv64.cyr ) > "$T/cu" 2> "$T/cu.err" || rc=$?
[ "$rc" = 0 ] || bad "named: the copy does not build: $(grep -m1 '^error' "$T/cu.err" || true)"
chmod +x "$T/cu"
run() { rc=0; "$T/cu" "$@" < "$T/u.cyr" > "$T/u.out" 2> "$T/u.err" || rc=$?; sz=$(wc -c < "$T/u.out" | tr -d ' '); ne=$(grep -c '^error' "$T/u.err" || true); }
printf 'var a = 1;\nvar b = 2;\nsyscall(60, a);\nsyscall(60, b);\n' > "$T/u.cyr"
run
[ "$rc" = 1 ] && [ "$sz" = 0 ] && ok "named: exit 1 and no image" || bad "named: rc $rc, $sz bytes, want exit 1 and no image"
[ "$ne" = 1 ] && ok "named: once" || bad "named: $ne errors for several uses of one emitter, want one"
grep -q '^error:<source>:3:[0-9]*: the riscv64 backend cannot compile this yet: EVLOAD is not written$' "$T/u.err" \
    && ok "named: EVLOAD, at its first use" || bad "named: EVLOAD at line 3 is not said: $(grep -m1 '^error' "$T/u.err" || true)"
run --syntax-only
[ "$rc" = 0 ] && [ "$sz" = 0 ] && [ "$ne" = 0 ] && ok "named: --syntax-only asks about the source alone" \
    || bad "named: --syntax-only: rc $rc, $sz bytes, $ne errors: $(grep -m1 '^error' "$T/u.err" || true)"
printf 'var a = 1;\nsyscall(60, a);\nsyscall(60, nosuch);\n' > "$T/u.cyr"
run
if [ "$rc" = 1 ] && [ "$sz" = 0 ] && [ "$ne" = 1 ] && grep -q "^error:<source>:3:.*'nosuch'" "$T/u.err"; then ok "named: a program with an error of its own prints that alone"
else bad "named: a program with an error of its own: rc $rc, $ne errors: $(grep '^error' "$T/u.err" | tr '\n' '|')"; fi
printf 'syscall(60, 7);\n' > "$T/u.cyr"
run
[ "$rc" = 0 ] && [ "$sz" -gt 0 ] && ok "named: a program that does not need it compiles" || bad "named: a program that does not need EVLOAD: rc $rc, $sz bytes"
# A global's constant literal is emitted, read, and its code taken back. EMOVI is taken away for one value.
sed 's/^fn EMOVI(S, v): i64 {/& if (v == 7777) { return _rv_unwritten(S, "EMOVI"); }/' $B/emit.cyr > "$T/t/$B/emit.cyr"
[ "$(diff $B/emit.cyr "$T/t/$B/emit.cyr" | grep -c '^>' || true)" = 1 ] || bad "named: EMOVI was not taken away (its definition is no longer one line of emit.cyr)"
rc=0; ( cd "$T/t" && "$CC" < src/main_riscv64.cyr ) > "$T/cu" 2> "$T/cu.err" || rc=$?
[ "$rc" = 0 ] || bad "named: the second copy does not build: $(grep -m1 '^error' "$T/cu.err" || true)"
printf 'syscall(60, 7777);\n' > "$T/u.cyr"
run
[ "$rc" = 1 ] && [ "$ne" = 1 ] || bad "named: EMOVI(7777) is not taken away: rc $rc, $ne errors"
# Its zero word stays in the image, and nothing runs it.
printf 'fn d(): i64 { return 7777; }\nsyscall(60, 7);\n' > "$T/u.cyr"
run
[ "$rc" = 0 ] && [ "$sz" -gt 0 ] && [ "$ne" = 0 ] && ok "named: a use in a fn nothing calls does not stop the compile" \
    || bad "named: a use in a fn nothing calls: rc $rc, $sz bytes: $(grep -m1 '^error' "$T/u.err" || true)"
printf 'fn d(): i64 { return 7777; }\nfn e(): i64 { return\n    7777; }\nsyscall(60, e());\nsyscall(60, 7777);\n' > "$T/u.cyr"
run
if [ "$rc" = 1 ] && [ "$sz" = 0 ] && [ "$ne" = 1 ] && grep -q '^error:<source>:3:.*: EMOVI is not written$' "$T/u.err"; then ok "named: a use in a fn live code calls, at the first one that is reached"
else bad "named: a use in a fn live code calls: rc $rc, $sz bytes, $ne errors, want one, at line 3: $(grep '^error' "$T/u.err" | tr '\n' '|')"; fi
printf 'struct P { a; b; }\nenum E { GA = 3; }\nvar g = P { 7777, GA };\nsyscall(60, g.b);\n' > "$T/u.cyr"
run
[ "$rc" = 0 ] && [ "$sz" -gt 0 ] && [ "$ne" = 0 ] && ok "named: a use that is taken back does not stop the compile" \
    || bad "named: a use that is taken back: rc $rc, $sz bytes: $(grep -m1 '^error' "$T/u.err" || true)"
# What is written there next can be zeros too, and is no use of the emitter.
back() {   # back <what> <the statement behind the global>
    printf 'struct P { a; b; }\nenum E { GA = 3; }\nvar g = P { 7777, GA };\n%s\nsyscall(60, g.b);\n' "$2" > "$T/u.cyr"
    run --allow-undef
    [ "$rc" = 0 ] && [ "$sz" -gt 0 ] && [ "$ne" = 0 ] && ok "named: a use that is taken back, and $1 there" \
        || bad "named: a use that is taken back, and $1 there: rc $rc, $sz bytes: $(grep -m1 '^error' "$T/u.err" || true)"
}
back "the call of an undefined fn" 'nope();'
back "a block's own zero bytes" 'asm { 0x00; 0x00; 0x00; 0x00; }'
printf 'nope();\nsyscall(60, 7777);\n' > "$T/u.cyr"
run --allow-undef
[ "$rc" = 1 ] && [ "$sz" = 0 ] && [ "$ne" = 1 ] && ok "named: --allow-undef is not for an emitter" || bad "named: --allow-undef: rc $rc, $sz bytes, $ne errors, want one error and no image"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
if [ -n "$SKIPS" ]; then echo "SKIP: $G: not found:$SKIPS; the other $GATE_ROWS rows are green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows: a riscv64 ELF that runs, $NW instruction words as assembled, and an emitter with no code yet stops the compile by name"
exit 0
