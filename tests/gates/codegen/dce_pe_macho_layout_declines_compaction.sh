#!/bin/sh
# Gate: CYRIUS_DCE=1 must not corrupt a PE's layout (v6.6.1), and takes the dead code out of an x86_64 Mach-O (6.8.6).
#
# WHY THIS EXISTS. v6.5.72 turned CYRIUS_DCE=1 from NOP-padding into real elimination:
# `wp_compact` physically removes dead bodies and shrinks GCP(S). But `_pe_layout(S)` runs at
# the TOP of FIXUP (x86/fixup.cyr:123) off the PRE-elimination code length, so every PE geometry
# field — section sizes, RVAs, PointerToRawData, and the IAT RVA the ftype=4 fixups are patched
# against — describes a layout the emitted code no longer has. EMITPE_EXEC then writes .idata at
# the POST-compaction cursor (`o = o + cp`) while the section header still names the
# pre-compaction offset. Measured on the filed repro: the whole import payload moved 128,512 B
# earlier, so the loader mapped the Import Address Table from what had become zero padding,
# every import resolved to 0, and the first `call *IAT(%rip)` faulted 0xC0000005 BEFORE main.
#
# THE INTEL-MAC MACH-O crashed beside it (exit 139 on ach) and declined with it from 6.6.1 to 6.8.5, but for another
# defect: its data follows the code and did not move with it. It moves since 6.7.11 (`_wp_data_follows`), so since 6.8.6
# this target compacts (axis 2, the other way round). What the compacted programs do is
# tests/gates/codegen/dce_x86_macho_compaction.sh's. With --pie it still declines, as ELF does (axes 4 and 9).
#
# ⭐ AXIS 3 IS NOT DECORATION. Axis 1 asserts that DCE stops changing the layout of a PE. DELETING DCE
# ENTIRELY WOULD SATISFY IT. Axis 3 pins that ELF still performs real elimination, so the decline
# is proven TARGET-SCOPED rather than a blanket disable. A gate that passes when the feature is
# gone would be worse than no gate.
#
# 6.6.18 — A DECLINE MUST SAY SO, AND WHY (axes 4-7). Every declining target printed exactly what
# a compacting one prints, `note: N unreachable fns (M bytes NOPed)`, so nothing told a user that
# the binary kept its dead bytes. The worst case was silent AND a cliff: on static x86 ELF, 4,096
# dead fns compact (4,456 B) and 4,097 do not (201,064 B), because the repair registry holds
# 4,096 runs and a saturated registry declines the whole pass. The reason rides INSIDE that note
# line — `(M bytes NOPed; compaction declined on <target>: <why>)` — so every downstream
# `grep -v "unreachable fns"` filter still removes it. Old compiler: axes 4 and 5 FAIL (measured:
# those builds printed only "N bytes NOPed").
#
# 6.7.14 — THE CLIFF IS GONE (axes 5 and 9). The run registry grows (util.cyr _wpnr_grow), so 4,097
# dead fns compact like 4,096 and the unset hint keeps its promise there; a run registry that
# declines now means an alloc failed. issues/archived/2026-10-15-kybernet-dce-compaction-cap-agnos-init.md
#
# MUTATION PROOF (6.7.22, re-run by programs/dev/mutate.cyr): the PE's decline dropped, so the compaction runs there
# (axis 1); the x86_64 Mach-O declined again (axis 2); ELF declined, the feature deleted (axis 3).
# mutant: pe_compacts src/backend/common/runtime.cyr _dce_compact_why "if (fmt == 3) {" => "if (fmt == 99) {" -> "axis 1: PE import payload MOVED"
# mutant: macho_declines src/backend/common/runtime.cyr _dce_compact_why "    var fmt = _emit_fmt(S);" => "    var fmt = _emit_fmt(S);\n    if (fmt == 1) { return \"it waits\"; }" -> "axis 2: no x86 Mach-O fn moved"
# mutant: elf_declines src/backend/common/runtime.cyr _dce_compact_why "return rw;" => "if (fmt == 0) { return \"off\"; }\n    return rw;" -> "axis 3: no ELF fn moved"
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CYCC="${CYCC:-$ROOT/build/cycc}"
case "$CYCC" in /*) ;; *) CYCC="$PWD/$CYCC" ;; esac
cd "$ROOT" || { echo "FAIL: dce_pe_macho_layout_declines_compaction: cannot cd to $ROOT"; exit 1; }
fail() { echo "FAIL: dce_pe_macho_layout_declines_compaction: $1"; exit 1; }
[ -x "$CYCC" ] || fail "no compiler at $CYCC"

WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: dce_pe_macho_layout_declines_compaction: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT INT TERM
mkdir -p "$WORK/src" "$WORK/lib"

# 6.7.19 (met): an include the vendored set below does not hold resolves through cycc's fallback,
# CYRIUS_HOME/versions/<VERSION>/lib — and run outside check.sh (whose CYRIUS_HOME is a throwaway
# staged from the tree) that was the LIVE store, the last release's lib: this gate went RED alone once
# alloc.cyr included the new lib/alloc_scope.cyr ("cannot open include file: lib/alloc_scope.cyr"),
# and green under check.sh. The fallback is this tree's lib now, wherever the gate runs.
_VER=$(cat "$ROOT/VERSION")
mkdir -p "$WORK/home/versions/$_VER" && cp -R "$ROOT/lib" "$WORK/home/versions/$_VER/lib" \
    || fail "could not stage the tree's lib as the include fallback"
CYRIUS_HOME="$WORK/home"
export CYRIUS_HOME

# The defect needs the (unreachable) stdlib set present — a bare file links nothing, yields a
# ~2.5 KB image and does NOT reproduce. Vendor the same set the filed repro declares.
for m in string alloc vec str fmt io syscalls fs tagged process args fnptr thread \
         assert bench freelist hashmap; do
    [ -f "$ROOT/lib/$m.cyr" ] && cp "$ROOT/lib/$m.cyr" "$WORK/lib/$m.cyr"
done
# Pull in the per-OS sub-includes those modules dispatch to, so the Windows/macOS forks link.
# ⚠ Not the async_* peers: none of the modules above includes them, and async_win.cyr's PE-only
# Winsock reroutes (8–10 values) would be pasted, unguarded, into the x86 Mach-O build, where 6.6.18
# refuses a generic syscall() with more than 6 arguments after the number. CHANGELOG [6.6.18]
for m in "$ROOT"/lib/*_win.cyr "$ROOT"/lib/*_windows.cyr "$ROOT"/lib/*_macos.cyr; do
    case "$(basename "$m")" in async_*) continue ;; esac
    [ -f "$m" ] && cp "$m" "$WORK/lib/$(basename "$m")"
done

cat > "$WORK/src/main.cyr" <<'EOF'
fn main() {
    syscall(1, 1, "ok\n", 3);
    return 0;
}
EOF

# Build via the same include-prepend the CLI performs, without depending on a `cyrius` on PATH.
SRC="$WORK/all.cyr"
: > "$SRC"
# `include` lines, not the files' bytes: since 6.6.20 lib/fnptr.cyr's fncall0..8 are exempt from
# the reserved-intrinsic refusal only as an INCLUDED fnptr.cyr; pasted into the main source they
# are refused, as any user fn of that name is.
for m in "$WORK"/lib/*.cyr; do echo "include \"lib/$(basename "$m")\"" >> "$SRC"; done
cat "$WORK/src/main.cyr" >> "$SRC"
# The ELF axis (3) gets the same set WITHOUT the macOS / Windows peers: no Linux build reaches them
# (lib/syscalls.cyr includes ONE peer per target), and pasted beside the Linux peer they collide —
# since 6.7.12 `const EPOLL_EVENT_SIZE` is declared in syscalls_x86_64_linux.cyr AND
# syscalls_macos.cyr, and a const declared twice is an error ("const 'EPOLL_EVENT_SIZE' is declared
# twice"), where the peers' same-name vars only warned. CHANGELOG [6.7.12]
SRC_ELF="$WORK/all_elf.cyr"
: > "$SRC_ELF"
for m in "$WORK"/lib/*.cyr; do
    case "$(basename "$m")" in *_win.cyr|*_windows.cyr|*_macos.cyr) continue ;; esac
    echo "include \"lib/$(basename "$m")\"" >> "$SRC_ELF"
done
cat "$WORK/src/main.cyr" >> "$SRC_ELF"
# The x86 Mach-O axis (2) gets it WITHOUT the Windows peers: no Mach-O build reaches them, and
# lib/thread_win.cyr names _TLOCAL_WIN_NB, which lib/thread_local.cyr defines only in a PE build
# ("undefined variable '_TLOCAL_WIN_NB'"). CHANGELOG [6.7.22]
SRC_MO="$WORK/all_mo.cyr"
: > "$SRC_MO"
for m in "$WORK"/lib/*.cyr; do
    case "$(basename "$m")" in *_win.cyr|*_windows.cyr) continue ;; esac
    echo "include \"lib/$(basename "$m")\"" >> "$SRC_MO"
done
cat "$WORK/src/main.cyr" >> "$SRC_MO"

build() {  # build <outfile> <env-assignments...>   (compiles $SRC)
    out="$1"; shift
    if ! (cd "$WORK" && env "$@" "$CYCC" < "$SRC" > "$out" 2>"$WORK/err.txt"); then
        # The first error, not the last line: a compile that reports an error still prints the
        # unreachable-fns note last, which hid the cause. CHANGELOG [6.7.12]
        fail "compile failed for $out: $(grep -m1 '^error' "$WORK/err.txt" || tail -1 "$WORK/err.txt")"
    fi
    [ -s "$out" ] || fail "compile produced an empty $out"
}

# ---- axis 1: PE import payload must not move under DCE -------------------------------------
build "$WORK/pe_off.exe" CYRIUS_TARGET_WIN=1
build "$WORK/pe_dce.exe" CYRIUS_TARGET_WIN=1 CYRIUS_DCE=1

pe_marker() { grep -abo 'ExitProcess' "$1" | head -1 | cut -d: -f1; }
A=$(pe_marker "$WORK/pe_off.exe")
B=$(pe_marker "$WORK/pe_dce.exe")
[ -n "$A" ] || fail "axis 1: no ExitProcess import string in the non-DCE PE — repro no longer valid"
[ -n "$B" ] || fail "axis 1: no ExitProcess import string in the DCE PE — import payload destroyed"
if [ "$A" != "$B" ]; then
    fail "axis 1: PE import payload MOVED under CYRIUS_DCE=1 ($A -> $B). The section header still
      names the pre-compaction offset, so the loader maps the IAT from zero padding and the
      first call *IAT(%rip) faults 0xC0000005 at startup."
fi

# ---- axis 2: an x86 Mach-O loses its dead code --------------------------------------------
# The fns move (the CYRIUS_SYMS dump, which a compaction rewrites from the moved offsets). The image's size alone would
# not show it: CYRIUS_DCE=1 also drops the globals and the string bytes that only dead code uses. CHANGELOG [6.8.6]
SRC="$SRC_MO"
build "$WORK/mo_off" CYRIUS_MACHO=1 CYRIUS_SYMS="$WORK/mo_off.syms"
build "$WORK/mo_dce" CYRIUS_MACHO=1 CYRIUS_DCE=1 CYRIUS_SYMS="$WORK/mo_dce.syms"
MA=$(wc -c < "$WORK/mo_off" | tr -d ' ')
MB=$(wc -c < "$WORK/mo_dce" | tr -d ' ')
[ -s "$WORK/mo_off.syms" ] || fail "axis 2: CYRIUS_SYMS wrote no symbol dump for the x86 Mach-O build"
if cmp -s "$WORK/mo_off.syms" "$WORK/mo_dce.syms"; then
    fail "axis 2: no x86 Mach-O fn moved under CYRIUS_DCE=1 ($MA -> $MB B): its dead code stays"
fi
[ "$MB" -lt "$MA" ] || fail "axis 2: the x86 Mach-O image did not get smaller under CYRIUS_DCE=1 ($MA -> $MB)"

# ---- axis 3: ANTI-VACUOUS — ELF must still really eliminate --------------------------------
SRC="$SRC_ELF"
build "$WORK/elf_off" CYRIUS_DCE_UNSET=1 CYRIUS_SYMS="$WORK/elf_off.syms"
build "$WORK/elf_dce" CYRIUS_DCE=1 CYRIUS_SYMS="$WORK/elf_dce.syms"
EA=$(wc -c < "$WORK/elf_off" | tr -d ' ')
EB=$(wc -c < "$WORK/elf_dce" | tr -d ' ')
if [ "$EB" -ge "$EA" ]; then
    fail "axis 3: ELF did NOT shrink under CYRIUS_DCE=1 ($EA -> $EB). The PE decline has
      become a blanket disable — axis 1 would then pass with the feature deleted."
fi
# The image alone stopped proving it in 6.7.21: CYRIUS_DCE=1 also drops dead globals and string bytes, so it
# shrinks with no code removed. The fn addresses must move (axis 2's dump). CHANGELOG [6.7.22]
[ -s "$WORK/elf_off.syms" ] || fail "axis 3: CYRIUS_SYMS wrote no symbol dump for the ELF build"
if cmp -s "$WORK/elf_off.syms" "$WORK/elf_dce.syms"; then
    fail "axis 3: no ELF fn moved under CYRIUS_DCE=1 ($EA -> $EB B is dropped data alone): the code elimination is gone"
fi

# ---- axes 4-7: a decline is REPORTED, inside the unreachable-fns note, with its reason -------
# A small probe with exactly three dead fns; `shared;` needs its own copy (the directive is first), whose dead
# fns are internal (`_`): an export is a root (6.7.21, dce_shared_exports_rooted.sh), so `dead_a` there is live.
cat > "$WORK/p3.cyr" <<'EOF'
fn dead_a(x): i64 { return x + 1; }
fn dead_b(x): i64 { return x * 2; }
fn dead_c(x): i64 { return x - 3; }
fn main(): i64 { return 7; }
var e = main();
EOF
{ echo 'shared;'; sed 's/fn dead_/fn _dead_/' "$WORK/p3.cyr"; } > "$WORK/p3s.cyr"
# A dead fn the length decoder refuses (0x06 is invalid in 64-bit mode), so nothing is NOP-safe:
# dead code present, zero bytes padded.
printf 'fn dead_x(): i64 {\n    asm { 0x06; }\n    return 0;\n}\nfn main(): i64 { return 7; }\nvar e = main();\n' > "$WORK/p0.cyr"

pbuild() {  # pbuild <compiler> <src> <errfile> <env-assignments...> — stderr kept for the axes
    pcc="$1"; psrc="$2"; perr="$3"; shift 3
    prc=0
    env "$@" "$pcc" < "$psrc" > "$WORK/p.out" 2> "$perr" || prc=$?
    [ "$prc" = 0 ] || fail "compile of $(basename "$psrc") failed (rc $prc): $(tail -1 "$perr")"
    [ -s "$WORK/p.out" ] || fail "compile of $(basename "$psrc") produced an empty binary"
}
declined() {  # declined <axis> <errfile> <target word> <reason word>
    dn=$(grep -c 'compaction declined' "$2" || true)
    [ "$dn" = 1 ] || fail "$1: expected exactly one 'compaction declined on $3' report, got $dn: $(cat "$2")"
    dl=$(grep 'compaction declined' "$2")
    printf '%s\n' "$dl" | grep -Eq '^note: [0-9]+ unreachable fns \([0-9]+ bytes NOPed; compaction declined on ' \
        || fail "$1: the decline is not carried INSIDE the unreachable-fns note (a line of its own escapes every grep -v 'unreachable fns' filter): $dl"
    printf '%s\n' "$dl" | grep -Fq "declined on $3: " || fail "$1: wrong target word (want '$3'): $dl"
    printf '%s\n' "$dl" | grep -Fq "$4" || fail "$1: the reason does not name '$4': $dl"
}

# axis 4: each x86 decline path names its target and its reason
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a4pe.err" CYRIUS_DCE=1 CYRIUS_TARGET_WIN=1
declined "axis 4 (PE)" "$WORK/a4pe.err" "PE" "import table"
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a4mo.err" CYRIUS_DCE=1 CYRIUS_MACHO=1 CYRIUS_PIE=1
declined "axis 4 (x86 Mach-O, --pie)" "$WORK/a4mo.err" "x86_64 Mach-O" "position-independent"
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a4pie.err" CYRIUS_DCE=1 CYRIUS_PIE=1
declined "axis 4 (--pie)" "$WORK/a4pie.err" "x86_64 ELF (--pie)" "position-independent"
pbuild "$CYCC" "$WORK/p3s.cyr" "$WORK/a4so.err" CYRIUS_DCE=1
declined "axis 4 (shared;)" "$WORK/a4so.err" "x86_64 ELF (shared;)" "shared object"

# axis 5: the old registry cliff, both sides. Until 6.7.14 4,096 one-line dead fns compacted and
# 4,097 saturated the 4,096-run registry, so the whole pass declined. Both compact now, to the same
# size class, and neither reports a decline.
for n in 4096 4097; do
    awk -v n="$n" 'BEGIN { for (i = 0; i < n; i++) printf "fn d%d(): i64 { return %d; }\n", i, i;
                           print "fn main(): i64 { return 7; }"; print "var e = main();" }' > "$WORK/g$n.cyr"
    pbuild "$CYCC" "$WORK/g$n.cyr" "$WORK/a5_$n.err" CYRIUS_DCE=1
    grep -q 'dead code eliminated' "$WORK/a5_$n.err" \
        || fail "axis 5: $n dead fns do not compact: $(cat "$WORK/a5_$n.err")"
    if grep -q 'compaction declined' "$WORK/a5_$n.err"; then fail "axis 5: $n dead fns report a decline: $(cat "$WORK/a5_$n.err")"; fi
    [ "$(wc -c < "$WORK/p.out")" -lt 8192 ] || fail "axis 5: $n dead fns compact to $(wc -c < "$WORK/p.out") B, not under 8 KB"
done

# axis 6 (anti-vacuous): the compacting target says it compacted, and reports NO decline
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a6.err" CYRIUS_DCE=1
grep -q 'dead code eliminated' "$WORK/a6.err" || fail "axis 6: static x86 ELF no longer compacts the probe: $(cat "$WORK/a6.err")"
if grep -q 'compaction declined' "$WORK/a6.err"; then fail "axis 6: static x86 ELF compacted and ALSO reported a decline: $(cat "$WORK/a6.err")"; fi

# axis 7: nothing padded, nothing to decline — a PE build whose only dead fn is not NOP-safe
# reports "0 bytes NOPed" and no decline (anti-vacuous: the note itself must be there)
pbuild "$CYCC" "$WORK/p0.cyr" "$WORK/a7.err" CYRIUS_DCE=1 CYRIUS_TARGET_WIN=1
grep -q '^note: 1 unreachable fns (0 bytes NOPed' "$WORK/a7.err" \
    || fail "axis 7: the probe no longer yields a dead fn with 0 NOP-safe bytes — it proves nothing: $(cat "$WORK/a7.err")"
if grep -q 'compaction declined' "$WORK/a7.err"; then fail "axis 7: a PE build that padded 0 bytes reported a decline: $(cat "$WORK/a7.err")"; fi

# axis 8: since 6.8.4 aarch64 ELF, arm64 Mach-O and riscv64 ELF compact (through 6.8.3 they NOP-filled and said so),
# --pie and CYRIUS_WX=0 too, and since 6.8.6 an x86_64 Mach-O: they say it, report no decline, and the fns that stay
# have moved. One FIXUP call site covers aarch64 ELF, native aarch64 and arm64 Mach-O. The cross compilers are built
# from THIS tree (never a stale build/cycc_aarch64). What the compacted programs do is
# tests/gates/codegen/dce_word_compaction.sh's and dce_x86_macho_compaction.sh's.
xrc=0
"$CYCC" < src/main_aarch64.cyr > "$WORK/cc_x" 2> "$WORK/cc_x.err" || xrc=$?
[ "$xrc" = 0 ] && [ -s "$WORK/cc_x" ] || fail "axis 8: cannot cross-build cycc_aarch64 from src/main_aarch64.cyr (rc $xrc): $(tail -1 "$WORK/cc_x.err")"
chmod +x "$WORK/cc_x"
"$CYCC" < src/main_riscv64.cyr > "$WORK/cc_r" 2> "$WORK/cc_x.err" || xrc=$?
[ "$xrc" = 0 ] && [ -s "$WORK/cc_r" ] || fail "axis 8: cannot cross-build cycc_riscv64 from src/main_riscv64.cyr (rc $xrc): $(tail -1 "$WORK/cc_x.err")"
chmod +x "$WORK/cc_r"
compacts() {  # compacts <row> <compiler> <env-assignment>
    pbuild "$2" "$WORK/p3.cyr" "$WORK/a8.err" "$3" CYRIUS_SYMS="$WORK/a8_0.syms"
    pbuild "$2" "$WORK/p3.cyr" "$WORK/a8.err" "$3" CYRIUS_DCE=1 CYRIUS_SYMS="$WORK/a8_1.syms"
    grep -q '^note: [0-9]* bytes of dead code eliminated$' "$WORK/a8.err" || fail "axis 8 ($1): the probe does not compact: $(cat "$WORK/a8.err")"
    if grep -q 'compaction declined' "$WORK/a8.err"; then fail "axis 8 ($1): compacted and ALSO reported a decline: $(cat "$WORK/a8.err")"; fi
    m0=$(sed -n 's/ main$//p' "$WORK/a8_0.syms"); m1=$(sed -n 's/ main$//p' "$WORK/a8_1.syms")
    [ -n "$m0" ] && [ -n "$m1" ] && [ $((0x$m1)) -lt $((0x$m0)) ] || fail "axis 8 ($1): main is at '$m0' without the flag and at '$m1' with it: no code left the image"
}
compacts "x86_64 Mach-O" "$CYCC" CYRIUS_MACHO=1
compacts "aarch64 ELF" "$WORK/cc_x" CYRIUS_WX=1
compacts "aarch64 ELF, --pie" "$WORK/cc_x" CYRIUS_PIE=1
compacts "aarch64 ELF, CYRIUS_WX=0" "$WORK/cc_x" CYRIUS_WX=0
compacts "arm64 Mach-O" "$WORK/cc_x" CYRIUS_MACHO_ARM=1
compacts "riscv64 ELF" "$WORK/cc_r" CYRIUS_WX=1

# axis 9: with CYRIUS_DCE UNSET, the hint stops promising elimination on a target that cannot
# eliminate. It read "set CYRIUS_DCE=1 to eliminate" everywhere (dce_eliminates.sh:5 records the
# same broken promise from v6.5.72); a declining target now says NOP-fill, and why.
hinted() {  # hinted <axis> <errfile> <target word>
    hl=$(grep 'unreachable fns' "$2" || true)
    [ -n "$hl" ] || fail "$1: no unreachable-fns note at all — the probe proves nothing: $(cat "$2")"
    if printf '%s\n' "$hl" | grep -q 'to eliminate'; then fail "$1: the hint still promises elimination on $3: $hl"; fi
    printf '%s\n' "$hl" | grep -Eq '^note: [0-9]+ unreachable fns \([0-9]+ bytes .*set CYRIUS_DCE=1 to NOP-fill them; no compaction on ' \
        || fail "$1: the hint does not say NOP-fill (inside the unreachable-fns note): $hl"
    printf '%s\n' "$hl" | grep -Fq "no compaction on $3: " || fail "$1: wrong target word (want '$3'): $hl"
}
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a9pe.err" CYRIUS_TARGET_WIN=1
hinted "axis 9 (PE)" "$WORK/a9pe.err" "PE"
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a9mo.err" CYRIUS_MACHO=1 CYRIUS_PIE=1
hinted "axis 9 (x86 Mach-O, --pie)" "$WORK/a9mo.err" "x86_64 Mach-O"
pbuild "$CYCC" "$WORK/p3.cyr" "$WORK/a9pie.err" CYRIUS_PIE=1
hinted "axis 9 (--pie)" "$WORK/a9pie.err" "x86_64 ELF (--pie)"
# past the old 4,096-run registry: =1 compacts there since 6.7.14, so unset keeps the promise
pbuild "$CYCC" "$WORK/g4097.cyr" "$WORK/a9cap.err" CYRIUS_DCE_UNSET=1
grep -q '^note: 4097 unreachable fns ([0-9]* bytes .*set CYRIUS_DCE=1 to eliminate, CYRIUS_DCE_VERBOSE=1 to list)$' "$WORK/a9cap.err" \
    || fail "axis 9 (4097 dead fns, unset): the hint does not promise the elimination =1 performs: $(cat "$WORK/a9cap.err")"
# anti-vacuous: the targets that DO eliminate keep the promise, word for word
for r in "static x86 ELF|$CYCC|CYRIUS_WX=1" "x86_64 Mach-O|$CYCC|CYRIUS_MACHO=1" "aarch64 ELF|$WORK/cc_x|CYRIUS_WX=1" "arm64 Mach-O|$WORK/cc_x|CYRIUS_MACHO_ARM=1" "riscv64 ELF|$WORK/cc_r|CYRIUS_WX=1"; do
    c=${r#*|}
    pbuild "${c%|*}" "$WORK/p3.cyr" "$WORK/a9elf.err" "${c#*|}"
    grep -q '^note: [0-9]* unreachable fns ([0-9]* bytes .*set CYRIUS_DCE=1 to eliminate, CYRIUS_DCE_VERBOSE=1 to list)$' "$WORK/a9elf.err" \
        || fail "axis 9 (${r%%|*}): the eliminating target lost its 'set CYRIUS_DCE=1 to eliminate' hint: $(cat "$WORK/a9elf.err")"
done

echo "PASS: dce_pe_macho_layout_declines_compaction (PE payload pinned at $A; x86 Mach-O $MA -> $MB B; ELF $EA -> $EB B; declines named on PE, --pie, shared;; x86_64 Mach-O, aarch64 ELF, arm64 Mach-O and riscv64 ELF compact; 4,097 dead fns compact; the unset hint promises elimination only where it happens)"
