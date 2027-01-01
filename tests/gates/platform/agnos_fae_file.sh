#!/bin/sh
# Gate: CYRIUS_FAE=1 writes an agnos program as FAE, AGNOS's own format, with DUST: docs/fae-format.md, src/backend/fae/
#
# No machine here runs agnos, so a file is judged three ways. tests/fixtures/fae/fae_ref.cyr applies the format's rules,
# written from its text, with another SHA-256. It turns the image those rules give into an ELF, and that runs under the
# fake agnos kernel (tests/fixtures/agnos_sctrace.cyr) beside the same program built as an ELF. And it walks the stack
# of a program that faults, by the file's DUST.
#   rules    fae_ref gives the verdict of agnos's own reference script for 700 altered files (altered.txt: the script's
#            words, written once; to write them again, `load` of docs/development/proposals/2026-12-28-agnos-fae-*.md)
#   file     every shape of program loads, and holds as many data and zero bytes as its ELF; each fn has its DUST
#   runs     the same output, exit code and calls as the ELF, without and with CYRIUS_DCE=1; the agnos cycc, too
#   crossed  code that DCE takes below a 2 MB boundary keeps the data address that its instructions name
#   walk     the calls that led to a fault, and to each place where a fn's frame does not stand
#   dust     frame, saved registers, files, names; without DUST only its size, its hash and the end of the file differ
#   same     the same bytes twice, from the agnos cycc and from the Windows driver; no absolute path
#   refused  by name, rc 1, nothing written: at the byte where a limit lies, and by every driver this box runs; each
#            driver's source has the one line that does it, ahead of the compile (a Mac's compiler and the ARM one run
#            on ecb, ach and pi: scripts/cross-os-selfhost.sh; under qemu: fork_flag_parity.sh a64fmt)
#   elf      without the switch agnos gets its ELF
# mutant: code_base src/backend/x86/fixup.cyr _entry_base "if (_fae_on == 1) { return 0x400000; }" => "if (_fae_on == 1) { return 0x4000B0; }" -> "runs"
# mutant: data_derived src/backend/fae/emit.cyr EMITFAE "var da = _wx_dbase_frozen;" => "var da = _wx_data_vaddr(S, 0x400000, cp);" -> "crossed"
# mutant: tail_lost src/backend/fae/emit.cyr EMITFAE "+ 4096 - dsz;" => "- dsz;" -> "file"
# mutant: data_unhashed src/backend/fae/emit.cyr EMITFAE "_lk_sum(O + dfoff, dsz, O + 96);" => "" -> "file"
# mutant: dust_unhashed src/backend/fae/emit.cyr EMITFAE "_lk_sum(O + dat, du, O + 128);" => "" -> "file"
# mutant: padding_left src/backend/fae/emit.cyr EMITFAE "_wzero_to(O, 4096 + cp, dfoff);" => "" -> "file"
# mutant: gone_listed src/backend/fae/dust.cyr _dust_put "var fs = _dce_fn_at(fi);" => "var fs = L64(_fnt_offsets + fi * 8);" -> "dust"
# mutant: whole_host src/backend/fae/dust.cyr _dust_put "if (sp > 0) { at = _dust_piece(S, D, L64(stk + (sp - 1) * 8), fnc, at, s, top); }" => "if (sp > 0) { at = s; }" -> "file"
# mutant: closure_lost src/backend/fae/dust.cyr _dust_end "{ return fs + load32(_codebuf_base + fs - 4); }" => "{ return fs; }" -> "file"
# mutant: naked_framed src/backend/fae/dust.cyr _dust_frame "{ return 2; }" => "{ return 0; }" -> "walk"
# mutant: thread_goes_on src/backend/fae/dust.cyr _dust_piece "if (o == top) { fr = 1; }" => "" -> "dust"
# mutant: pushes_unread src/backend/fae/dust.cyr _dust_saved "return _dust_pushed(_codebuf_base + p);" => "return 0;" -> "dust: the registers that a fn"
# mutant: frame_taken_down_otherwise src/backend/x86/fn_write.cyr _fz_frame " || _TARGET_AGNOS == 1) {" => ") {" -> "walk: after it is taken down"
# mutant: tail_call_takes_it_down_otherwise src/backend/x86/fn_write.cyr _fe_epi "if (tail == 1 && _TARGET_AGNOS == 1)" => "if (tail == 9)" -> "walk: at the jump"
# mutant: saved_all src/backend/fae/dust.cyr _dust_saved "return (1 << k) - 1;" => "return 31;" -> "dust"
# mutant: tail_jump_unknown tests/fixtures/fae/fae_ref.cyr walk "elif (tail_jump(c) == 1) { ret = peek(pid, sp); }" => "" -> "walk"
# mutant: made_fn_file src/backend/fae/dust.cyr _dust_fid "if (_dfi_tab != 0) { v = L64(_dfi_tab + fi * 8); }" => "" -> "dust"
# mutant: async_mangled src/backend/fae/dust.cyr _dust_name "if (_fn_async_impl(S, fi) == 1) {" => "if (_fn_async_impl(S, fi) == 2) {" -> "dust"
# mutant: loser_listed src/backend/fae/dust.cyr _dust_piece "{ return end; }       # a losing body" => "{ o = fnc + _fnr_n; }       # a losing body" -> "dust"
# mutant: drive_kept src/backend/fae/dust.cyr _dust_path "if (load8(&c + 1) == 58) { abs = 1; }" => "" -> "dust"
# mutant: memory_edge src/backend/fae/emit.cyr EMITFAE "dsz + zsz, 0x2000000) == 1" => "dsz + zsz, 0x2000008) == 1" -> "refused"
# mutant: riscv64_silent src/main_riscv64.cyr - "if (_fae_needs_agnos(0) == 1) { syscall(SYS_EXIT, 1); }" => "" -> "refused"
# mutant: windows_silent src/main_win.cyr - "if (_fae_setup(_win_agnos) == 1) { syscall(SYS_EXIT, 1); }" => "_fae_setup(_win_agnos);" -> "refused"
# mutant: native_a64_silent src/main_aarch64_native.cyr - "if (_fae_needs_agnos(0) == 1) { syscall(SYS_EXIT, 1); }" => "" -> "refused: src/main_aarch64_native.cyr"
# mutant: macho_unended src/main_x86_macho.cyr - "if (_fae_setup(0) == 1) { syscall(SYS_EXIT, 1); }" => "_fae_setup(0);" -> "refused: src/main_x86_macho.cyr"
# mutant: root_kept src/backend/fae/dust.cyr _dust_path "cut = i + 1;" => "" -> "dust"
# mutant: beside_entry src/backend/fae/dust.cyr _dust_path "{ p = &b; }" => "{ }" -> "dust"
# mutant: name_by_cursor src/backend/fae/dust.cyr _dust_name "_fsn_spell(S, nm, GFMETH(S, fi), GFIC(S, fi, 0), GFIC(S, fi, 1))" => "_fn_src_name(S, fi, nm)" -> "dust"
# mutant: paths_on_names src/backend/fae/dust.cyr _dust_put " + (_fm_count + 2) * 4;" => ";" -> "dust"
# mutant: name_any_length src/backend/fae/emit.cyr _fae_text "if (n > max) {" => "if (n > max + 1) {" -> "refused"
# mutant: utf8_unread src/backend/fae/emit.cyr _fae_text "if (u == 0) { bad = 2; u = 1; }" => "if (u == 0) { u = 1; }" -> "refused"
# mutant: utf8_short_form src/backend/fae/emit.cyr _fae_u8 "if (c == 0xF0) { lo = 0x90; }" => "" -> "refused"
# mutant: names_merged src/backend/fae/dust.cyr _dust_str "    var at = _dust_nn;\n" => "    var at = 0;\n    while (at < _dust_nn) {\n        var q = 0;\n        while (load8(_dust_nb + at + q) == load8(p + q) && load8(p + q) != 0) { q = q + 1; }\n        if (load8(_dust_nb + at + q) == load8(p + q)) { return at; }\n        at = at + _cstr_len(_dust_nb + at) + 1;\n    }\n" -> "two fns with one name"
# mutant: part_from_entry tests/fixtures/fae/fae_ref.cyr walk "load32(first_part(e));" => "load32(e);" -> "second part starts"
# mutant: gap_unsaid tests/fixtures/fae/fae_ref.cyr look "if (pc - load32(e) >= load32(e + 4)) { return 0; }" => "" -> "no entry covers"
# mutant: path_as_it_lies src/backend/fae/dust.cyr _dust_str "if (n == 0) {" => "if (n == 0) { n = 1; }\n        if (n == 0) {" -> "dust"
# mutant: long_name_dropped src/backend/fae/emit.cyr _fae_text "if (_env_long == 1) {" => "if (_env_long == 2) {" -> "refused"
# mutant: kernel_written src/backend/x86/fixup.cyr FIXUP "if (_fae_mode_refused(S) == 1) { syscall(SYS_EXIT, 1); }" => "" -> "refused"
# mutant: too_large_written src/backend/fae/emit.cyr EMITFAE "0x1000000) == 1" => "0x1000008) == 1" -> "refused"
# CHANGELOG [6.8.6]
set -u
unset CYRIUS_POISON CYRIUS_BOUNDS CYRIUS_DCE CYRIUS_PIE CYRIUS_COVERAGE CYRIUS_FAE CYRIUS_TARGET_AGNOS CYRIUS_WX CYRIUS_RELEASE CYRIUS_DUST CYRIUS_SYMS CYRIUS_ASYNC CYRIUS_FAE_NAME CYRIUS_FAE_RELEASE CYRIUS_FAE_ENTRY
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: agnos_fae_file: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)   # a `..` in TMPDIR would be refused in an include
cd "$R" || exit 1
ROOT=$R
. "$R/tests/gates/drivers.inc"
CC=${CYCC:-"$R/build/cycc"}
case $CC in /*) ;; *) CC="$R/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL agnos_fae_file: no build/cycc"; exit 1; }
[ "$(uname -m)" = x86_64 ] && [ "$(uname -s)" = Linux ] || { echo "SKIP agnos_fae_file: runs x86_64 code on Linux"; exit 77; }
fails=0
rows=0
check() {
    rows=$((rows + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}
F="$R/tests/fixtures/fae"
"$CC" < "$F/fae_ref.cyr" > "$T/ref" 2> "$T/ref.err" && chmod +x "$T/ref" || { echo "FAIL agnos_fae_file: fae_ref.cyr did not build"; head -3 "$T/ref.err"; exit 1; }
"$CC" < tests/fixtures/agnos_sctrace.cyr > "$T/sct" 2> "$T/sct.err" && chmod +x "$T/sct" || { echo "FAIL agnos_fae_file: the fake kernel did not build"; exit 1; }

# fae <out> <source> [NAME=value ..]: rc of the compile; its messages in <out>.err
fae() { fo=$1; fs=$2; shift 2; frc=0; env CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 "$@" "$CC" < "$fs" > "$fo" 2> "$fo.err" || frc=$?; return $frc; }
elf() { fo=$1; fs=$2; shift 2; frc=0; env CYRIUS_TARGET_AGNOS=1 "$@" "$CC" < "$fs" > "$fo" 2> "$fo.err" || frc=$?; [ $frc -ne 0 ] || chmod +x "$fo"; return $frc; }
ref() { "$T/ref" "$@" 2>&1 || true; }

# ── rules ──
ref sample "$T/sample" > /dev/null
check "rules: the sample keeps the format" "ok entry 40 code 5000 at 6291456 data 300 zero 8000" "$(ref full "$T/sample")"
check "rules: the script's verdict for each altered file" "700 altered, 0 differ" "$(ref alter "$T/sample" "$F/altered.txt")"

# ── file ──
printf 'fn main(): i64 { return 7; }\n' > "$T/none.cyr"
printf 'include "lib/syscalls.cyr"\ninclude "lib/thread.cyr"\nfn body(a): i64 { return a; }\nvar z: i64[300000];\nfn main(): i64 { alloc_init(); var t = thread_create(&body, 1); thread_join(t); return z[5]; }\nvar r = main();\nsys_exit(r);\n' > "$T/thr.cyr"
# the data and zero bytes of an ELF: its second segment's p_filesz, and p_memsz - p_filesz
elfdata() { od -An -v -tu8 -j152 -N16 "$1" | awk '{ print $1, $2 - $1 }'; }
file() {  # name source [NAME=value ..]
    fn=$1; src=$2; shift 2
    if ! elf "$T/$fn.elf" "$src" "$@"; then check "file: $fn builds" built "no ELF"; return; fi
    if ! fae "$T/$fn.fae" "$src" CYRIUS_SYMS="$T/$fn.syms" "$@"; then check "file: $fn builds" built "$(head -1 "$T/$fn.fae.err")"; return; fi
    check "file: $fn loads, with its ELF's data and zero bytes" "ok $(elfdata "$T/$fn.elf")" "$(ref full "$T/$fn.fae" | awk '$1 == "ok" { print $1, $9, $11; next } { print }')"
}
for m in "" CYRIUS_DCE=1; do
    file "none$m" "$T/none.cyr" $m
    file "thr$m" "$T/thr.cyr" $m
    file "shapes$m" "$F/shapes.cyr" $m
    file "fmt$m" programs/cyrfmt.cyr $m
done
file bounds "$F/shapes.cyr" CYRIUS_BOUNDS=1
file poison "$F/shapes.cyr" CYRIUS_POISON=1
file release "$F/shapes.cyr" CYRIUS_RELEASE=1
# shapes.cyr defines one fn twice: the earlier body, 18 bytes, in an optimized build 11, has no entry
for n in none noneCYRIUS_DCE=1 thr thrCYRIUS_DCE=1 fmt fmtCYRIUS_DCE=1 shapes shapesCYRIUS_DCE=1 bounds poison release; do
    case $n in none* | thr* | fmt*) lost=0 ;; release) lost=11 ;; *) lost=18 ;; esac
    check "dust: $n has each fn, no other, and every byte but a losing body's" "0 bad, 0 more, $lost bytes without" "$(ref syms "$T/$n.fae" "$T/$n.syms")"
done

# FIXUP keeps a table 128 KB into the buffer that the file is made in. A program whose code ends just past there has its
# padding over it.
n=500
cs=0
while [ $n -lt 700 ] && [ "$cs" -lt 127100 ]; do
    awk -v n=$n 'BEGIN { for (i = 0; i < n; i++) printf "fn d%d(a, b, c): i64 { var x = a * %d + b; var y = x * c + a; var z = y - x * 3; if (z > a) { return x + y * z - b; } return y * 7 + z * c - a * b; }\nvar g%d = %d;\n", i, i + 3, i, i + 1;
        print "fn main(): i64 { return 0; }" }' > "$T/pad.cyr"
    fae "$T/pad.fae" "$T/pad.cyr" || true
    cs=$(ref load "$T/pad.fae" | awk '{ print $5 + 0 }')
    n=$((n + 8))
done
check "file: the padding over the compiler's own table is zero" "ok, code past 127100" "$(ref full "$T/pad.fae" | cut -d' ' -f1), code $([ "$cs" -ge 127100 ] && [ "$cs" -lt 130000 ] && echo past 127100 || echo "of $cs")"

# ── runs ──
# The same path for both, so that argv[0] and what a program prints of it are alike.
mkdir "$T/e" "$T/f"
ln -s "$R/lib" "$T/e/lib"
ln -s "$R/lib" "$T/f/lib"
runs() {  # label source lines args..: `lines` of output and exit in the fake kernel's log
    rl=$1; rs=$2; ln=$3; shift 3
    for m in "" CYRIUS_DCE=1; do
        elf "$T/e/p" "$rs" $m || true
        fae "$T/f/p.fae" "$rs" $m || true
        ref elf "$T/f/p.fae" "$T/f/p" > /dev/null
        for d in e f; do
            (cd "$T/$d" && "$T/sct" ./p cli "$@" > log 2>&1 3> out < /dev/null) || true
            { cat "$T/$d/out"; grep -v '^sc ' "$T/$d/log" || true; awk '$1 == "sc" { print $2 }' "$T/$d/log"; } > "$T/$d/all"
        done
        check "runs: $rl ${m:-plain}, as its ELF does" "same, $ln lines" "$(cmp -s "$T/e/all" "$T/f/all" && echo same || echo differ), $(grep -c '^txt\|^exit' "$T/f/log" || true) lines"
    done
}
runs "a program that prints its arguments" "$F/shapes.cyr" 5 one two
cp "$F/shapes.cyr" "$T/e/in.cyr"; cp "$F/shapes.cyr" "$T/f/in.cyr"
elf "$T/e/p" src/main.cyr || true
fae "$T/f/p.fae" src/main.cyr || true
ref elf "$T/f/p.fae" "$T/f/p" > /dev/null
(cd "$T/f" && CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 "$T/sct" ./p cli > log 2>&1 3> out < in.cyr) || true
fae "$T/shapes.again" "$F/shapes.cyr" || true
check "same: the agnos cycc, run from a FAE file, writes the FAE file that this one writes" same "$(cmp -s "$T/f/out" "$T/shapes.again" && echo same || echo "differ ($(wc -c < "$T/f/out") bytes)")"

# ── crossed ──
# Dead fns, 11,000 or as many more as it takes for 2 MB of code, which puts the data at 0x800000. With DCE a few KB are left.
n=8000; at=0
while [ "$at" != 8388608 ] && [ "$n" -lt 60000 ]; do
n=$((n + 3000))
awk -v n="$n" 'BEGIN { for (i = 0; i < n; i++) printf "fn d%d(a, b, c): i64 { var x = a * %d + b; var y = x * c + a; var z = y - x * 3; if (z > a) { return x + y * z - b; } return y * 7 + z * c - a * b; }\n", i, i + 3;
    print "var g = 5;"; print "fn main(): i64 { g = g + 37; return g; }" }' > "$T/big.cyr"
fae "$T/big.fae" "$T/big.cyr" || true
at=$(ref load "$T/big.fae" | awk '{ print $7 }')
done
check "crossed: $n dead fns are 2 MB of code" 8388608 "$at"
fae "$T/big.fae" "$T/big.cyr" CYRIUS_DCE=1 || true
check "crossed: the data stays at the address in the code" 8388608 "$(ref load "$T/big.fae" | awk '{ print $7 }')"
ref elf "$T/big.fae" "$T/big.elf" > /dev/null
check "crossed: and the program runs" "exit 42 0 0 0 0" "$("$T/sct" "$T/big.elf" plain 2>&1 | tail -1)"

# ── walk ──
walk() {  # label mode expected [fn first|last]
    wl=$1; wm=$2; we=$3; shift 3
    sed "s/^var mode = 0;/var mode = $wm;/" "$F/crash.cyr" > "$T/c.cyr"
    for m in "" CYRIUS_DCE=1 CYRIUS_RELEASE=1; do      # the last one: the fns written again as nodes (src/common/fn_nodes.cyr)
        fae "$T/c.fae" "$T/c.cyr" CYRIUS_FAE_ENTRY=src/crash.cyr $m || true
        ref elf "$T/c.fae" "$T/c.elf" > /dev/null
        check "walk: $wl ${m:-plain}" "$we" "$(ref walk "$T/c.fae" "$T/c.elf" "$@" | sed 's/ src.crash.cyr$//' | tr '\n' ',')"
    done
}
walk "through a method, a generic, a closure and a tail call" 0 "signal 11,P.poke,deep<i32>,<closure>,apply,many,main,<top level>,"
walk "it stops at a fn without a frame, and says so" 1 "signal 8,bad0,hop,(no frame),"
walk "a call to nowhere" 2 "signal 11,? not in the program,atnull,main,<top level>,"
walk "before the frame is set up" 3 "stop,early,main,<top level>," early first
walk "after it is taken down" 4 "stop,late,main,<top level>," late last
walk "at the jump of a tail call" 0 "stop,tail,main,<top level>," tail jump
walk "where a fn's second part starts: its frame stands" 0 "stop,many,main,<top level>," many part
walk "in code that no entry covers, and it says so" 5 "stop,? in no entry,between,main,<top level>," - gap

# ── dust ──
entry() { ref dust "$1" | awk -v n="$2" '{ m = $6; for (i = 7; i <= NF; i++) m = m " " $i } m == n { print $3, $4, $5; exit }'; }
entry_file() { ref dust "$1" | awk -v n="$2" '$6 == n { print $5, $6; exit }'; }
check "dust: a thread's stack begins in _thr_entry" 1 "$(entry "$T/thr.fae" _thr_entry | cut -d' ' -f1)"
check "dust: the top level is where a stack begins" "1 0 <source>" "$(entry "$T/thr.fae" '<top level>')"
check "dust: one register saved, rbx" "0 1 <source>" "$(entry "$T/shapes.fae" one_kept)"
check "dust: no register saved" "0 0 <source>" "$(entry "$T/shapes.fae" none_kept)"
printf 'fn h(x): i64 { return x * 3 + 1; }\nfn three(a, b, c): i64 { return h(a) + a * b * c + h(b) * a + h(c) * b + c; }\nfn main(): i64 { return three(1, 2, 3); }\n' > "$T/kept.cyr"
fae "$T/kept.fae" "$T/kept.cyr" CYRIUS_RELEASE=1 || true
check "dust: the registers that a fn written as nodes pushes" "0 15 <source>" "$(entry "$T/kept.fae" three)"
# Two closures, and the private `_helper` of two files: equal texts, four fns.
mkdir "$T/two"
for i in 1 2; do printf 'private\nfn _helper(x): i64 { var f = |y| y + %s; return x + (f != 0); }\npublic fn p%s(): i64 { return _helper(1); }\n' $i $i > "$T/two/h$i.cyr"; done
printf 'include "h1.cyr"\ninclude "h2.cyr"\nfn main(): i64 { return p1() + p2(); }\n' > "$T/two/in.cyr"
(cd "$T/two" && fae "$T/two.fae" in.cyr) || true
check "dust: two fns with one name have two strings, and the parts of one fn have one" "2 h1.cyr _helper,1 h1.cyr <closure>,2 h2.cyr _helper,1 h2.cyr <closure>," "$(ref fns "$T/two.fae" | grep '_helper\|closure' | tr '\n' ',')"
printf 'mod net;\nfn f(): i64 { return 1; }\nmod app;\nfn g(): i64 { return net_f(); }\nfn main(): i64 { return g(); }\n' > "$T/mod.cyr"
fae "$T/mod.fae" "$T/mod.cyr" || true
check "dust: a module's fns by their whole names" "<top net_f app_g app_main" "$(ref dust "$T/mod.fae" | awk '!s[$6]++ { print $6 }' | tr '\n' ' ' | sed 's/ $//')"
# Every fn behind the first statement, in nine files: the most entries there can be, and the paths right behind them.
mkdir "$T/late"
{ echo 'var x = 0;'; echo 'x = 1;'; for i in 1 2 3 4 5 6 7 8; do echo "include \"l$i.cyr\""; echo "fn l$i(): i64 { return $i; }" > "$T/late/l$i.cyr"; done; echo 'fn main(): i64 { return l1() + l2() + l3() + l4() + l5() + l6() + l7() + l8(); }'; } > "$T/late/in.cyr"
(cd "$T/late" && fae "$T/late.fae" in.cyr) || true
check "dust: many files behind the most entries" "ok <source> <top level> 9 l8.cyr l8" "$(ref full "$T/late.fae" | cut -d' ' -f1) $(ref dust "$T/late.fae" | awk 'NR == 1 { print $5, $6, $7 }') $(ref dust "$T/late.fae" | awk '!s[$5]++ { n++ } END { print n }') $(entry_file "$T/late.fae" l8)"
mkdir -p "$T/p/src/sub" "$T/p/lib" "$T/abs"
echo 'fn a(): i64 { return 1; }' > "$T/p/src/a.cyr"
echo 'fn b(): i64 { return 1; }' > "$T/p/src/sub/b.cyr"
echo 'fn d(): i64 { return 1; }' > "$T/p/lib/d.cyr"
echo 'fn x(): i64 { return 1; }' > "$T/abs/x.cyr"
printf '#@incdir src\n#@srcline\ninclude "a.cyr"\ninclude "./src/sub/b.cyr"\ninclude "lib/d.cyr"\ninclude "%s/abs/x.cyr"\nfn main(): i64 { return a() + b() + d() + x(); }\n' "$T" > "$T/p/in.cyr"
(cd "$T/p" && fae "$T/p.fae" in.cyr CYRIUS_FAE_ENTRY=/some/where/src/main.cyr CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1) || true
check "dust: a path is the project's, never this machine's" "lib/d.cyr main.cyr src/a.cyr src/sub/b.cyr x.cyr" "$(ref dust "$T/p.fae" | awk '{ print $5 }' | sort -u | tr '\n' ' ' | sed 's/ $//')"
fae "$T/win.fae" "$T/none.cyr" 'CYRIUS_FAE_ENTRY=C:\some\where\main.cyr' || true
check "dust: nor is a path of Windows" "main.cyr" "$(entry_file "$T/win.fae" main | cut -d' ' -f1)"
l1=$(printf 'caf\351')
echo 'fn l1(): i64 { return 1; }' > "$T/p/$l1.cyr"
printf 'include "%s.cyr"\nfn main(): i64 { return l1(); }\n' "$l1" > "$T/p/l1.cyr"
(cd "$T/p" && fae "$T/l1.fae" l1.cyr) || true
check "dust: a byte of a path that is not UTF-8 is written as U+FFFD" "ok 636166efbfbd2e637972" "$(ref full "$T/l1.fae" | cut -d' ' -f1-2 | sed 's/ entry$//') $(entry_file "$T/l1.fae" l1 | cut -d' ' -f1 | tr -d '\n' | od -An -tx1 | tr -d ' \n')"
# A constructor and a closure have no `fn` of their own; their file is the one they are written in.
printf 'enum Kind { Ka(v); Kb(v); }\nfn mk(): i64 { var c = |x| x + 1; return c != 0; }\n' > "$T/made.cyr"
printf 'include "lib/syscalls.cyr"\ninclude "lib/alloc.cyr"\ninclude "%s/made.cyr"\nfn main(): i64 { var k = Ka(1); return mk() + (k != 0); }\nvar r = main();\nsys_exit(r);\n' "$T" > "$T/makes.cyr"
fae "$T/makes.fae" "$T/makes.cyr" CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1 || true
check "dust: a constructor and a closure are in the file they are written in" "made.cyr Ka made.cyr <closure>" "$(entry_file "$T/makes.fae" Ka) $(entry_file "$T/makes.fae" '<closure>')"
printf 'include "lib/syscalls.cyr"\ninclude "lib/async.cyr"\nasync fn work(n): i64 { var k = n + 1; return k * 2; }\nfn main(): i64 { var h = work(3); return await h; }\nvar r = main();\nsys_exit(r);\n' > "$T/async.cyr"
fae "$T/async.fae" "$T/async.cyr" CYRIUS_ASYNC=1 || true
check "dust: an async fn and its body have the fn's name" "2 0" "$(ref dust "$T/async.fae" | awk '$6 == "work" { n++ } $6 ~ /[$]/ { m++ } END { print n + 0, m + 0 }')"
fae "$T/nodust" "$F/shapes.cyr" CYRIUS_DUST=0 || true
check "dust: without it, a file that loads" "ok" "$(ref full "$T/nodust" | cut -d' ' -f1)"
check "dust: only its size, its hash and the end differ" "0" "$(cmp -l "$T/nodust" "$T/shapes.again" 2>/dev/null | awk '!(($1 >= 45 && $1 <= 48) || ($1 >= 129 && $1 <= 160)) { n++ } END { print n + 0 }')"

# ── same ──
fae "$T/twice" "$F/shapes.cyr" || true
check "same: the same bytes twice" same "$(cmp -s "$T/twice" "$T/shapes.again" && echo same || echo differ)"
# The other drivers this box runs. Windows's writes the format too; its own system does not matter to the file.
mkdir "$T/cc"
others=$(drivers here=direct driver!=main)
for d in $others; do drv_cc "$d" "$T/cc" & done; wait
wrc=0; env CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 "$T/cc/main_win" < "$F/shapes.cyr" > "$T/w.fae" 2> /dev/null || wrc=$?
check "same: the Windows driver writes the same file" "0 same" "$wrc $(cmp -s "$T/w.fae" "$T/shapes.again" && echo same || echo differ)"

# ── refused ──
no() {  # label text source [NAME=value ..]
    nl=$1; nt=$2; ns=$3; shift 3
    nrc=0
    env CYRIUS_TARGET_AGNOS=1 CYRIUS_FAE=1 "$@" "$CC" < "$ns" > "$T/no" 2> "$T/no.err" || nrc=$?
    check "refused: $nl" "rc 1, 0 bytes, said" "rc $nrc, $(wc -c < "$T/no" | tr -d ' ') bytes, $(grep -q "^error: $nt" "$T/no.err" && echo said || head -1 "$T/no.err")"
}
N32=0123456789012345678901234567890x
no "a name of 32 bytes" "the project's name is 32 bytes long" "$T/none.cyr" CYRIUS_FAE_NAME=$N32
no "a name of 300 bytes" "the project's name is too long" "$T/none.cyr" CYRIUS_FAE_NAME="$(printf '%0300d' 7)"
no "a name with a tab" "the project's name holds a control byte" "$T/none.cyr" CYRIUS_FAE_NAME="$(printf 'a\tb')"
no "a name with a delete" "the project's name holds a control byte" "$T/none.cyr" CYRIUS_FAE_NAME="$(printf 'a\177b')"
no "a name that is not UTF-8" "the project's name is not UTF-8" "$T/none.cyr" CYRIUS_FAE_NAME="$l1"
# Each edge of UTF-8, from both sides: a short form, half a UTF-16 pair, past U+10FFFF, a cut character, a byte alone.
got=""
for u in '\302\200' '\337\277' '\340\240\200' '\355\237\277' '\356\200\200' '\360\220\200\200' '\364\217\277\277' \
    '\200' '\301\277' '\302' '\302a' '\340\237\277' '\342\202' '\342\202a' '\355\240\200' '\360\217\277\277' '\360\220\200' '\364\220\200\200' '\365\200\200\200' '\377'; do
    if fae "$T/u" "$T/none.cyr" CYRIUS_FAE_NAME="$(printf "a$u")"; then got=$got+; else got=$got-; fi
done
check "refused: no other text, at each edge of UTF-8" "+++++++-------------" "$got"
no "a version of 16 bytes" "the project's version is 16 bytes long" "$T/none.cyr" CYRIUS_FAE_RELEASE=1.2.3-alpha.4567
for d in kernel shared object; do
    { echo "$d;"; cat "$T/none.cyr"; } > "$T/$d.cyr"
    no "$d;" "\`$d;\` is not supported for FAE output" "$T/$d.cyr"
done
no "--pie" "a FAE file has its code at 0x400000 and cannot be --pie" "$T/none.cyr" CYRIUS_PIE=1
no "CYRIUS_WX=0" "a FAE file keeps its code and its data apart" "$T/none.cyr" CYRIUS_WX=0
no "a Linux program" "CYRIUS_FAE=1 writes agnos's own format" "$T/none.cyr" CYRIUS_TARGET_AGNOS=0
no "a PE" "CYRIUS_FAE=1 writes agnos's own format" "$T/none.cyr" CYRIUS_TARGET_AGNOS=0 CYRIUS_TARGET_WIN=1
no "a Mach-O" "CYRIUS_FAE=1 writes agnos's own format" "$T/none.cyr" CYRIUS_TARGET_AGNOS=0 CYRIUS_MACHO=1
for d in $others; do
    drc=0; env CYRIUS_FAE=1 "$T/cc/$d" < "$T/none.cyr" > "$T/no" 2> "$T/no.err" || drc=$?
    check "refused: by $d, a program that is not agnos's" "rc 1, 0 bytes, said" "rc $drc, $(wc -c < "$T/no" | tr -d ' ') bytes, $(grep -q "^error: CYRIUS_FAE=1 writes agnos's own format" "$T/no.err" && echo said || head -1 "$T/no.err")"
done
for d in $(drivers); do
    # the lines that end the compiler on the refusal, of all that ask for it, and where they stand
    got=$(sed 's/#.*//' "src/$d.cyr" | awk '
        /^if \(_fae_(setup|needs_agnos)\([a-z0-9_]+\) == 1\) \{ syscall\(SYS_EXIT, 1\); \}[ ]*$/ { n++; at = NR }
        /_fae_(setup|needs_agnos)\(/ { all++ }
        /^PREPROCESS\(S\);/ { if (!pp) pp = NR }
        END { print n + 0, "of", all + 0, (n && pp && at < pp ? "before" : "not before"), "the compile" }')
    check "refused: src/$d.cyr ends on CYRIUS_FAE=1 without its target" "1 of 1 before the compile" "$got"
done
# The two limits at their byte: a first build says what the program holds besides its array.
arr() { printf 'fn main(): i64 { return 0; }\nvar a: u8[%s]%s;\n' "$1" "$2" > "$T/lim.cyr"; }
arr 16000000 ' = { 1 }'; fae "$T/lim.fae" "$T/lim.cyr" CYRIUS_DUST=0 || true
n=$((16000000 + 16777216 - $(wc -c < "$T/lim.fae")))
arr $n ' = { 1 }'; fae "$T/lim.fae" "$T/lim.cyr" CYRIUS_DUST=0 || true
check "refused: not a file of 16 MB" "ok 16777216" "$(ref full "$T/lim.fae" | cut -d' ' -f1) $(wc -c < "$T/lim.fae" | tr -d ' ')"
arr $((n + 8)) ' = { 1 }'
no "8 bytes over 16 MB of file" "the program is too large for a FAE file: the bytes of head, code and data are 16777224," "$T/lim.cyr"
arr 33000000 ''; fae "$T/lim.fae" "$T/lim.cyr" || true
n=$((33000000 + 33554432 - $(ref full "$T/lim.fae" | awk '{ n = $9 + $11 } END { print n + 0 }')))
arr $n ''; fae "$T/lim.fae" "$T/lim.cyr" || true
check "refused: not data of 32 MB" "33554432" "$(ref full "$T/lim.fae" | awk '{ print $9 + $11 }')"
arr $((n + 8)) ''
no "8 bytes over 32 MB of memory" "the program is too large for a FAE file: the bytes of data and zeros are 33554440," "$T/lim.cyr"
fae "$T/n31" "$T/none.cyr" CYRIUS_FAE_NAME=0123456789012345678901234567890 CYRIUS_FAE_RELEASE=1.2.3-alpha.456 || true
check "refused: not a name of 31 bytes and a version of 15" "0123456789012345678901234567890 1.2.3-alpha.456" "$(dd if="$T/n31" bs=1 skip=160 count=48 2>/dev/null | tr '\0' ' ' | awk '{ print $1, $2 }')"

# ── elf ──
elf "$T/x0" "$F/shapes.cyr" CYRIUS_FAE=0 || true
elf "$T/x1" "$F/shapes.cyr" || true
check "elf: CYRIUS_FAE=0 is the ELF" "same 7f454c46" "$(cmp -s "$T/x0" "$T/x1" && echo same || echo differ) $(od -An -tx1 -N4 "$T/x0" | tr -d ' ')"

[ $rows -ge 87 ] || { echo "  FAIL: $rows rows ran, 87 wanted"; fails=$((fails + 1)); }
if [ $fails -ne 0 ]; then echo "FAIL agnos_fae_file: $fails of $rows rows"; exit 1; fi
echo "PASS agnos_fae_file: $rows rows"
