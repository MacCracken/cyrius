#!/bin/sh
# tests/gates/frontend/duplicate_fn_across_files_strict.sh — 6.7.19's D6 (the user, 2026-12-11)
#
# UNDER --strict, ONE PUBLIC FN DEFINED IN TWO FILES IS AN ERROR NAMING BOTH. Filed by ushma's port
# (issues/archived/2026-11-11-duplicate-fn-across-bundles-last-wins.md): bundle A defines
# `ideal_gas_pressure` (Pa) and calls it from its own `a_pressure_kpa`; bundle B defines the same
# name and signature (kPa). The program built with one warning among a bundle's others, and A's own
# call reached B's body — 2 where 2494 was meant. The user's decision (D6: "lean toward keeping it C
# - although if they are using strict it would be A"): by DEFAULT it stays the warning, last
# definition wins; `cycc --strict` — passed by `cyrius build --strict` and `[build] strict = true` —
# refuses it, naming both files. Two definitions in ONE file only warn, strict or not. `--strict`
# was accepted and read by nothing from 6.3.2 through 6.7.18, and `[build] strict` a HELD key.
#
# Axis 1 (the compiler, raw, both modes): the cross-file pair; one file's redefinition; the private
# split (either side); an arity or a call-signature mismatch is that one error, under --strict with
# no warning and no strict error beside it; include-once (one spelling twice) and two spellings of
# one file (`a.cyr` / `./a.cyr`, `d/../a.cyr`, and `sub/a2.cyr` beside `a2.cyr` reached through the
# entry's `#@incdir` — one file is the path each include OPENS; a CWD `a2.cyr` is another file and is
# refused); the main source against an included file; a forward call's
# placeholder; a one-file redefinition followed by another file's; three files (two errors); a
# generic fn, an impl method and a `mod` fn; --strict on a clean program is byte-identical; only the
# whole word `--strict` sets it (`--strictly`, `--strict-pin` do not).
# Axis 2 (cyrius build): the filed repro VERBATIM (the default: the warning, `= 2`, exit 1 — the
# decided default), then in its project `cyrius build --strict`, `[build] strict = true`,
# `strict = false` + `--strict` (the argument wins), `--print-config`, and a mistyped value; a project
# whose src/b.cyr includes "a.cyr" (resolved beside the entry) while src/main.cyr includes "src/a.cyr":
# one file, warned under --strict (B7); with a CWD a.cyr that include opens another file: refused (B7b).
# Axis 4 (cyrius build / test): `[build]` and `[test]` modules are files — two modules defining one
# public fn, or a module and the entry, are refused under --strict naming both (6.7.19 review); a
# module's diagnostics (the parser's, the preprocessor's, past an include in its text) name it.
# Every fork's argv arm is held by tests/gates/toolchain/fork_flag_parity.sh's strict rows.
#
# MUTATIONS (scratch copies of src/, 6.7.19): `_fn_dup_xfile` answering 0 -> RED R2 R5s R6 R9 R11
# R12 R13a-c B2 B3 B4 (32 checks; the pre-fix compiler reds the same); the main.cyr `--strict` arm
# deleted -> RED the same (the flag never set); `_fm_same_fid` answering 0 past `a == b` -> RED R8;
# `_fn_dup_strict`'s call after `_dsg_check` deleted -> RED R2 R9 R11 R12 R13a-c B2-B4 (the warning
# withheld and nothing in its place: rc 0, silent). 6.7.19 review: `_fm_same_fid` comparing the folded
# SPELLINGS again (`_fm_resolve` copying `p` as written) -> RED R8c B7 (the incdir alias refused as two
# files); `_fm_canon` without its `..` arm -> RED R8b.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: duplicate_fn_across_files_strict: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: duplicate_fn_across_files_strict: no compiler at $CC"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: duplicate_fn_across_files_strict: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0; ROWS=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }

# ── axis 1: the compiler ────────────────────────────────────────────────────────────────
D="$W/c"; mkdir -p "$D"
w() { f=$1; shift; printf '%b' "$*" > "$D/$f"; }
w a.cyr    'fn f(): i64 { return 1; }\n'
w b.cyr    'fn f(): i64 { return 2; }\n'
w c.cyr    'fn f(): i64 { return 3; }\n'
w b1.cyr   'fn f(x): i64 { return 3; }\n'
w bf.cyr   'fn f(): f64 { return 2.0; }\n'
w aa.cyr   'fn g(): i64 { return 1; }\nfn g(): i64 { return 2; }\n'
w pa.cyr   'private\nfn f(): i64 { return 1; }\npublic fn a_entry(): i64 { return f(); }\n'
w pb.cyr   'private\nfn f(): i64 { return 2; }\npublic fn b_entry(): i64 { return f(); }\n'
w fwd.cyr  'fn caller(): i64 { return f(); }\n'
w ga.cyr   'fn gid<T>(x: T): T { return x; }\n'
w gb.cyr   'fn gid<T>(x: T): T { return x + 1; }\n'
w ia.cyr   'struct P { x; }\nimpl P { fn get(self): i64 { return 1; } }\n'
w ib.cyr   'impl P { fn get(self): i64 { return 2; } }\n'
w ma.cyr   'mod m;\nfn h(): i64 { return 1; }\n'
w mb.cyr   'mod m;\nfn h(): i64 { return 2; }\n'
w x1.cyr   'include "a.cyr"\ninclude "b.cyr"\nsyscall(60, f());\n'
w one.cyr  'include "aa.cyr"\nsyscall(60, g());\n'
w pv1.cyr  'include "pa.cyr"\ninclude "b.cyr"\nsyscall(60, a_entry() * 10 + f());\n'
w pv2.cyr  'include "a.cyr"\ninclude "pb.cyr"\nsyscall(60, f() * 10 + b_entry());\n'
w ar.cyr   'include "a.cyr"\ninclude "b1.cyr"\nsyscall(60, f(1));\n'
w sg.cyr   'include "a.cyr"\ninclude "bf.cyr"\nsyscall(60, 0);\n'
w once.cyr 'include "a.cyr"\ninclude "a.cyr"\nsyscall(60, f());\n'
w spel.cyr 'include "a.cyr"\ninclude "./a.cyr"\ninclude ".//a.cyr"\nsyscall(60, f());\n'
w src.cyr  'include "a.cyr"\nfn f(): i64 { return 5; }\nsyscall(60, f());\n'
w fw.cyr   'include "fwd.cyr"\ninclude "b.cyr"\nsyscall(60, caller());\n'
w oneb.cyr 'include "aa.cyr"\nfn g(): i64 { return 9; }\nsyscall(60, g());\n'
w three.cyr 'include "a.cyr"\ninclude "b.cyr"\ninclude "c.cyr"\nsyscall(60, f());\n'
w gen.cyr  'include "ga.cyr"\ninclude "gb.cyr"\nsyscall(60, gid(4));\n'
w imp.cyr  'include "ia.cyr"\ninclude "ib.cyr"\nvar p = P { 7 };\nsyscall(60, p.get());\n'
w mod.cyr  'include "ma.cyr"\ninclude "mb.cyr"\nsyscall(60, m_h());\n'
w clean.cyr 'include "a.cyr"\nfn add(x, y): i64 { return x + y; }\nsyscall(60, add(f(), 41));\n'
mkdir -p "$D/d" "$D/sub"
w dotdot.cyr 'include "a.cyr"\ninclude "d/../a.cyr"\nsyscall(60, f());\n'
w sub/a2.cyr 'fn f(): i64 { return 1; }\n'
w sub/b2.cyr 'include "a2.cyr"\nfn g(): i64 { return f() + 1; }\n'
w incd.cyr '#@incdir sub\ninclude "sub/a2.cyr"\ninclude "sub/b2.cyr"\nsyscall(60, g());\n'

# run <file> <flag|-> : RC, RUN (the program's exit, or "none" when nothing was written), ERR
run() {
    RC=0
    if [ "$2" = - ]; then ( cd "$D" && "$CC" < "$1" > "$1.out" 2> "$1.err" ) || RC=$?
    else ( cd "$D" && "$CC" "$2" < "$1" > "$1.out" 2> "$1.err" ) || RC=$?; fi
    RUN=none
    if [ -s "$D/$1.out" ]; then chmod +x "$D/$1.out"; RUN=0; "$D/$1.out" || RUN=$?; fi
    grep -v '^note:' "$D/$1.err" > "$D/$1.msg" || true
    ROWS=$((ROWS + 1))
}
# want <row> <rc> <run> <the exact diagnostics, one per line, or "">
want() {
    printf '%b' "$4" > "$D/want.msg"
    [ "$RC" = "$2" ] || fail "$1: rc $RC (want $2)"
    [ "$RUN" = "$3" ] || fail "$1: the program ran $RUN (want $3)"
    cmp -s "$D/want.msg" "$D/$F.msg" || { fail "$1: the diagnostics differ"; echo "      want:"; sed 's/^/        /' "$D/want.msg"; echo "      got:"; sed 's/^/        /' "$D/$F.msg"; }
}
WX='warning:b.cyr:1:1: duplicate fn '"'"'f'"'"' (last definition wins; first defined in a.cyr)\n'
EX='error:b.cyr:1:1: duplicate fn '"'"'f'"'"' is defined in a.cyr and b.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n'
x=$FAIL
F=x1.cyr;   run $F -;         want "R1 the cross-file pair, default: warned, the last wins" 0 2 "$WX"
F=x1.cyr;   run $F --strict;  want "R2 the cross-file pair, --strict: refused naming both files, nothing written" 1 none "$EX"
F=one.cyr;  run $F --strict;  want "R3 one file's redefinition, --strict: still the warning" 0 2 'warning:aa.cyr:2:1: duplicate fn '"'"'g'"'"' (last definition wins; first defined in aa.cyr)\n'
F=pv1.cyr;  run $F --strict;  want "R4 a private f split from b.cyr's public f, --strict: silent" 0 12 ''
F=pv2.cyr;  run $F --strict;  want "R4b a.cyr's public f and a private f in pb.cyr, --strict: silent" 0 12 ''
AR='error:b1.cyr:1:1: duplicate fn '"'"'f'"'"' disagrees about arity: this one takes 1, the one in a.cyr takes 0 (last definition wins, so calls to the other arity would silently mis-bind)\n'
F=ar.cyr;   run $F -;         want "R5 an arity mismatch, default: the warning and the arity error (unchanged)" 1 none "warning:b1.cyr:1:1: duplicate fn 'f' (last definition wins; first defined in a.cyr)\n$AR"
F=ar.cyr;   run $F --strict;  want "R5s an arity mismatch, --strict: the arity error alone" 1 none "$AR"
SG='error:bf.cyr:1:1: duplicate fn '"'"'f'"'"' disagrees about its return type with the one in a.cyr (last definition wins, so calls compiled against that one would reach this body through the wrong calling convention)\n'
F=sg.cyr;   run $F --strict;  want "R6 a return-type mismatch, --strict: the signature error alone" 1 none "$SG"
F=once.cyr; run $F --strict;  want "R7 one spelling included twice (include-once), --strict: no duplicate at all" 0 1 ''
F=spel.cyr; run $F --strict;  want "R8 one file under three spellings (a.cyr, ./a.cyr, .//a.cyr), --strict: one file, warned" 0 1 "warning:./a.cyr:1:1: duplicate fn 'f' (last definition wins; first defined in a.cyr)\nwarning:.//a.cyr:1:1: duplicate fn 'f' (last definition wins; first defined in ./a.cyr)\n"
CYRIUS_ALLOW_PARENT_INCLUDES=1; export CYRIUS_ALLOW_PARENT_INCLUDES
F=dotdot.cyr; run $F --strict; want "R8b one file as a.cyr and d/../a.cyr, --strict: one file, warned" 0 1 "warning:d/../a.cyr:1:1: duplicate fn 'f' (last definition wins; first defined in a.cyr)\n"
unset CYRIUS_ALLOW_PARENT_INCLUDES
F=incd.cyr; run $F --strict;  want "R8c sub/a2.cyr, and a2.cyr reached through the entry's #@incdir, --strict: one file, warned" 0 2 "warning:a2.cyr:1:1: duplicate fn 'f' (last definition wins; first defined in sub/a2.cyr)\n"
w a2.cyr 'fn f(): i64 { return 7; }\n'
F=incd.cyr; run $F --strict;  want "R8d a CWD a2.cyr too (the include opens it, CWD first), --strict: two files, refused" 1 none "error:a2.cyr:1:1: duplicate fn 'f' is defined in sub/a2.cyr and a2.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
rm -f "$D/a2.cyr"
F=src.cyr;  run $F -;         want "R9d the main source against a.cyr, default: warned" 0 5 "warning:<source>:2:1: duplicate fn 'f' (last definition wins; first defined in a.cyr)\n"
F=src.cyr;  run $F --strict;  want "R9 the main source against a.cyr, --strict: refused" 1 none "error:<source>:2:1: duplicate fn 'f' is defined in a.cyr and <source>: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=fw.cyr;   run $F --strict;  want "R10 a forward call's placeholder then one definition, --strict: silent" 0 2 ''
F=oneb.cyr; run $F --strict;  want "R11 a one-file redefinition, then another file's, --strict: the warning, then the error" 1 none "warning:aa.cyr:2:1: duplicate fn 'g' (last definition wins; first defined in aa.cyr)\nerror:<source>:2:1: duplicate fn 'g' is defined in aa.cyr and <source>: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=three.cyr; run $F --strict; want "R12 three files, --strict: two errors" 1 none "${EX}error:c.cyr:1:1: duplicate fn 'f' is defined in b.cyr and c.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=gen.cyr;  run $F --strict;  want "R13a a generic fn in two files, --strict" 1 none "error:gb.cyr:1:1: duplicate fn 'gid' is defined in ga.cyr and gb.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=imp.cyr;  run $F --strict;  want "R13b an impl method in two files, --strict" 1 none "error:ib.cyr:1:10: duplicate fn 'P_get' is defined in ia.cyr and ib.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=mod.cyr;  run $F --strict;  want "R13c a mod fn in two files, --strict" 1 none "error:mb.cyr:2:1: duplicate fn 'm_h' is defined in ma.cyr and mb.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=clean.cyr; run $F -; cp "$D/$F.out" "$D/clean.0"
F=clean.cyr; run $F --strict; want "R14 a clean program, --strict: builds" 0 42 ''
cmp -s "$D/clean.0" "$D/clean.cyr.out" || fail "R14 a clean program: --strict changed the output"
F=x1.cyr;   run $F --strictly;   want "R15a --strictly is not --strict: the warning" 0 2 "$WX"
F=x1.cyr;   run $F --strict-pin; want "R15b --strict-pin is not --strict: the warning" 0 2 "$WX"
[ "$FAIL" = "$x" ] && echo "  ok axis 1: the compiler — refused under --strict only across two files; one file, private, include-once, placeholders untouched"

# ── axis 2: cyrius build, the filed repro ───────────────────────────────────────────────
REPRO="$ROOT/docs/development/issues/repros/2026-11-11-duplicate-fn-across-bundles-last-wins.sh"
[ -f "$REPRO" ] || REPRO="$ROOT/docs/development/issues/archived/repros/2026-11-11-duplicate-fn-across-bundles-last-wins.sh"
[ -f "$REPRO" ] || { echo "FAIL: duplicate_fn_across_files_strict: the filed repro is in neither issues/repros/ nor issues/archived/repros/"; exit 1; }
"$CC" < cbt/cyrius.cyr > "$W/cyrius.bin" 2> "$W/cyrius.err" || { echo "FAIL: duplicate_fn_across_files_strict: cbt/cyrius.cyr does not build"; tail -3 "$W/cyrius.err"; exit 1; }
# A throwaway home the repro's pin (6.7.18) resolves in: its stdlib is this tree's lib/ (a copy),
# its cycc this tree's. CYRIUS_RESOLVED=1: no re-exec into a released slot.
PIN=6.7.18
mkdir -p "$W/bin" "$W/home/bin" "$W/home/versions/$PIN" "$W/rt"
cp "$W/cyrius.bin" "$W/bin/cyrius" && chmod +x "$W/bin/cyrius"
ln -s "$CC" "$W/home/bin/cycc"
cp -R "$ROOT/lib" "$W/home/versions/$PIN/lib"
# ... and the slot the tree's cycc itself falls back to for a `lib/` include its project does not hold
# (`_VERSION_TOOLCHAIN`, the tree's VERSION — M4's module includes lib/syscalls.cyr from a project with no
# lib/). With only the pin's slot staged, M4 went red at every version bump that moved VERSION off PIN.
TV=$(cat "$ROOT/VERSION")
[ "$TV" = "$PIN" ] || { mkdir -p "$W/home/versions/$TV" && cp -R "$ROOT/lib" "$W/home/versions/$TV/lib"; }
cy() { env PATH="$W/bin:$PATH" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 CYRIUS_NO_WARN_PIN_DRIFT=1 TMPDIR="$W/rt" "$@"; }
x=$FAIL
RC=0; cy bash "$REPRO" > "$W/repro.out" 2>&1 || RC=$?
ROWS=$((ROWS + 1))
[ "$RC" = 1 ] || fail "B1 the filed repro verbatim: rc $RC (want 1 — the decided default: the warning, the last definition wins)"
grep -qF "warning:src/b.cyr:2:1: duplicate fn 'ideal_gas_pressure' (last definition wins; first defined in src/a.cyr)" "$W/repro.out" || fail "B1 the filed repro: no duplicate warning naming both files"
grep -qF "a_pressure_kpa x 1000 = 2" "$W/repro.out" || fail "B1 the filed repro: the program did not print '= 2'"
P=$(ls -d "$W/rt"/tmp.* 2>/dev/null | head -1)
[ -n "$P" ] && [ -f "$P/cyrius.cyml" ] || { echo "FAIL: duplicate_fn_across_files_strict: the repro left no project under $W/rt"; sed 's/^/    /' "$W/repro.out"; exit 1; }
cp "$P/cyrius.cyml" "$P/cyrius.cyml.orig"
RX="error:src/b.cyr:2:1: duplicate fn 'ideal_gas_pressure' is defined in src/a.cyr and src/b.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)"
# bld <row> <want rc> <args...>
bld() {
    row=$1; wrc=$2; shift 2
    rm -f "$P/build/dupfn"
    RC=0; ( cd "$P" && cy cyrius build "$@" ) > "$W/b.out" 2>&1 || RC=$?
    ROWS=$((ROWS + 1))
    [ "$RC" = "$wrc" ] || { fail "$row: rc $RC (want $wrc)"; sed 's/^/      /' "$W/b.out" | head -5; }
    if [ "$wrc" = 1 ]; then
        grep -qF "$RX" "$W/b.out" || fail "$row: the error naming src/a.cyr and src/b.cyr is missing"
        [ -e "$P/build/dupfn" ] && fail "$row: a binary was written"
    else
        grep -qF "duplicate fn 'ideal_gas_pressure' (last definition wins; first defined in src/a.cyr)" "$W/b.out" || fail "$row: the warning is missing"
    fi
    if grep -q 'strict is HELD' "$W/b.out"; then fail "$row: [build] strict was warned as HELD"; fi
}
bld "B2 cyrius build --strict" 1 --strict src/main.cyr build/dupfn
sed 's|^output = "build/dupfn"|output = "build/dupfn"\nstrict = true|' "$P/cyrius.cyml.orig" > "$P/cyrius.cyml"
bld "B3 [build] strict = true" 1
( cd "$P" && cy cyrius build --print-config ) > "$W/pc.out" 2>&1
ROWS=$((ROWS + 1))
grep -qxF '  build.strict = true  (manifest: [build] strict)' "$W/pc.out" || { fail "B5 --print-config: no 'build.strict = true  (manifest: [build] strict)' line"; grep 'strict' "$W/pc.out" | sed 's/^/      /'; }
sed 's|^output = "build/dupfn"|output = "build/dupfn"\nstrict = false|' "$P/cyrius.cyml.orig" > "$P/cyrius.cyml"
bld "B4 [build] strict = false, then --strict (the argument wins)" 1 --strict
bld "B4b [build] strict = false: the default" 0
sed 's|^output = "build/dupfn"|output = "build/dupfn"\nstrict = "yes"|' "$P/cyrius.cyml.orig" > "$P/cyrius.cyml"
RC=0; ( cd "$P" && cy cyrius build ) > "$W/b.out" 2>&1 || RC=$?
ROWS=$((ROWS + 1))
{ [ "$RC" != 0 ] && grep -q 'strict' "$W/b.out" && grep -q 'true or false' "$W/b.out"; } || fail "B6 [build] strict = \"yes\": rc $RC, not refused by name"
cp "$P/cyrius.cyml.orig" "$P/cyrius.cyml"
# B7 / B7b: one file reached through two spellings, the second resolved beside the entry (`#@incdir`).
Q="$W/rt/incproj"
mkdir -p "$Q/src"
printf '[package]\nname = "incproj"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/incproj"\n' "$PIN" > "$Q/cyrius.cyml"
printf 'fn fa(): i64 { return 1; }\n' > "$Q/src/a.cyr"
printf 'include "a.cyr"\nfn fb(): i64 { return fa() + 1; }\n' > "$Q/src/b.cyr"
printf 'include "src/a.cyr"\ninclude "src/b.cyr"\nsyscall(60, fb());\n' > "$Q/src/main.cyr"
RC=0; ( cd "$Q" && cy cyrius build --strict ) > "$W/q.out" 2>&1 || RC=$?
ROWS=$((ROWS + 1))
[ "$RC" = 0 ] || { fail "B7 src/a.cyr and a.cyr beside the entry, --strict: rc $RC (want 0, one file)"; sed 's/^/      /' "$W/q.out" | head -4; }
grep -qF "warning:a.cyr:1:1: duplicate fn 'fa' (last definition wins; first defined in src/a.cyr)" "$W/q.out" || fail "B7: the one-file warning is missing"
QR=none; if [ -s "$Q/build/incproj" ]; then QR=0; "$Q/build/incproj" || QR=$?; fi
[ "$QR" = 2 ] || fail "B7: the program ran $QR (want 2)"
rm -f "$Q/build/incproj"
printf 'fn fa(): i64 { return 7; }\n' > "$Q/a.cyr"
RC=0; ( cd "$Q" && cy cyrius build --strict ) > "$W/q.out" 2>&1 || RC=$?
ROWS=$((ROWS + 1))
[ "$RC" = 1 ] || { fail "B7b a CWD a.cyr too (another file), --strict: rc $RC (want 1)"; sed 's/^/      /' "$W/q.out" | head -4; }
grep -qF "error:a.cyr:1:1: duplicate fn 'fa' is defined in src/a.cyr and a.cyr: under --strict two files may not define one public fn" "$W/q.out" || fail "B7b: the error naming src/a.cyr and a.cyr is missing"
[ -e "$Q/build/incproj" ] && fail "B7b: a binary was written"
[ "$FAIL" = "$x" ] && echo "  ok axis 2: the filed repro is the decided default (warned, = 2, exit 1); --strict and [build] strict refuse it naming both files, nothing written"

# ── axis 3: an `async fn`'s duplicate is named as written (6.7.19, met with D6) ─────────
# Its body is minted `af$impl`, and every duplicate diagnostic — the warning, the --strict error,
# the arity and signature errors — and #regalloc's skip warning said `'af$impl'`, a name no source
# spells (`_fn_def_prname`). Mutation: `_fn_def_prname` printing the whole name -> RED A1-A5.
x=$FAIL
cp -R "$ROOT/lib" "$D/lib"
w asa.cyr 'async fn af(): i64 { return 1; }\n'
w asb.cyr 'async fn af(): i64 { return 2; }\n'
w asc.cyr 'async fn af(a): i64 { return a; }\n'
w asd.cyr 'async fn af(): f64 { return 1.0; }\n'
w as1.cyr 'include "lib/alloc.cyr"\ninclude "asa.cyr"\ninclude "asb.cyr"\nsyscall(60, 0);\n'
w as2.cyr 'include "lib/alloc.cyr"\ninclude "asa.cyr"\ninclude "asc.cyr"\nsyscall(60, 0);\n'
w as3.cyr 'include "lib/alloc.cyr"\ninclude "asa.cyr"\ninclude "asd.cyr"\nsyscall(60, 0);\n'
w rg.cyr  'include "lib/alloc.cyr"\n#regalloc\nasync fn ra(): i64 {\n    asm { 0x90; }\n    return 1;\n}\nsyscall(60, 0);\n'
arun() { CYRIUS_ASYNC=1; export CYRIUS_ASYNC; run "$@"; unset CYRIUS_ASYNC; }
F=as1.cyr; arun $F -;        want "A1 an async fn in two files, default: warned as 'af'" 0 0 "warning:asb.cyr:1:7: duplicate fn 'af' (last definition wins; first defined in asa.cyr)\n"
F=as1.cyr; arun $F --strict; want "A2 an async fn in two files, --strict: refused as 'af'" 1 none "error:asb.cyr:1:7: duplicate fn 'af' is defined in asa.cyr and asb.cyr: under --strict two files may not define one public fn (rename one, or make it private to its file)\n"
F=as2.cyr; arun $F --strict; want "A3 an async fn's arity mismatch: 'af'" 1 none "error:asc.cyr:1:7: duplicate fn 'af' disagrees about arity: this one takes 1, the one in asa.cyr takes 0 (last definition wins, so calls to the other arity would silently mis-bind)\n"
F=as3.cyr; arun $F -;        want "A4 an async fn's return-type mismatch, default: 'af' twice" 1 none "warning:asd.cyr:1:7: duplicate fn 'af' (last definition wins; first defined in asa.cyr)\nerror:asd.cyr:1:7: duplicate fn 'af' disagrees about its return type with the one in asa.cyr (last definition wins, so calls compiled against that one would reach this body through the wrong calling convention)\n"
F=rg.cyr;  arun $F -;        want "A5 #regalloc skipped on an async fn with asm: 'ra'" 0 0 "warning:<source>:3:12: 'ra': #regalloc skipped — fn contains inline asm (hardcoded stack offsets)\n"
[ "$FAIL" = "$x" ] && echo "  ok axis 3: an async fn's duplicate and #regalloc diagnostics name it as written, never 'af\$impl'"

# ── axis 4: `[build]` / `[test]` modules are files (6.7.19 review) ──────────────────────
# cbt pastes a module's text into the translation unit, so it had no file of its own: two
# modules defining one public fn were "one file" and --strict passed it (mod/a.cyr's own
# call reached mod/b.cyr's body, exit 2), and a module's diagnostics named `<source>:N`, N
# counted in the temp. cbt writes `#@module "<path>" <lines>` before each module's text
# (cbt/build.cyr `_mat_module`) and cycc attributes those lines to the module. Mutations
# (2026-12-11): `_pp_mod_open` answering -1 -> RED M1 M2 M3 M4 M6 (every module line `<source>`'s
# again; M5's preprocessor diagnostic is named by `_pp_mod_scan`, which reads the markers itself);
# cbt writing no marker (`_mat_mod_name_ok` answering 0) -> RED M1-M6.
x=$FAIL
M="$W/rt/modproj"
mkdir -p "$M/src" "$M/mod" "$M/support" "$M/tests"
mman() {   # mman <[build] modules list> [<[test] modules list>]
    printf '[package]\nname = "modproj"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/modproj"\nmodules = [%s]\n' "$PIN" "$1" > "$M/cyrius.cyml"
    [ -n "${2:-}" ] && printf '\n[test]\nmodules = [%s]\n' "$2" >> "$M/cyrius.cyml"
    return 0
}
mb() {   # mb <row> <args...>: cyrius build in $M; RC, RUN, the output in $W/m.out
    row=$1; shift
    rm -f "$M/build/modproj"
    RC=0; ( cd "$M" && cy cyrius build "$@" ) > "$W/m.out" 2>&1 || RC=$?
    RUN=none; if [ -s "$M/build/modproj" ]; then RUN=0; "$M/build/modproj" || RUN=$?; fi
    ROWS=$((ROWS + 1))
}
printf 'fn fa(): i64 { return 1; }\nfn ga(): i64 { return fa(); }\n' > "$M/mod/a.cyr"
printf 'fn fa(): i64 { return 2; }\n' > "$M/mod/b.cyr"
printf 'syscall(60, ga());\n' > "$M/src/main.cyr"
mman '"mod/a.cyr", "mod/b.cyr"'
mb M1 --strict
{ [ "$RC" = 1 ] && [ "$RUN" = none ] && grep -qF "error:mod/b.cyr:1:1: duplicate fn 'fa' is defined in mod/a.cyr and mod/b.cyr: under --strict two files may not define one public fn" "$W/m.out"; } \
    || { fail "M1 two [build] modules defining fa, --strict: rc $RC, ran $RUN (want rc 1 naming mod/a.cyr and mod/b.cyr, nothing written)"; sed 's/^/      /' "$W/m.out" | head -4; }
mb M2
{ [ "$RC" = 0 ] && [ "$RUN" = 2 ] && grep -qF "warning:mod/b.cyr:1:1: duplicate fn 'fa' (last definition wins; first defined in mod/a.cyr)" "$W/m.out"; } \
    || { fail "M2 the same, default: rc $RC, ran $RUN (want the warning naming both, the last wins: 2)"; sed 's/^/      /' "$W/m.out" | head -4; }
printf 'fn fa(): i64 { return 9; }\nsyscall(60, ga());\n' > "$M/src/main.cyr"
mman '"mod/a.cyr"'
mb M3 --strict
{ [ "$RC" = 1 ] && grep -qF "error:<source>:1:1: duplicate fn 'fa' is defined in mod/a.cyr and <source>: under --strict" "$W/m.out"; } \
    || { fail "M3 a module and the entry defining fa, --strict: rc $RC (want 1 naming mod/a.cyr and <source>)"; sed 's/^/      /' "$W/m.out" | head -4; }
printf 'syscall(60, ga());\n' > "$M/src/main.cyr"
printf 'fn fa(): i64 { return 1; }\ninclude "lib/syscalls.cyr"\nfn ga(): i64 { return undefined_in_a; }\n' > "$M/mod/a.cyr"
mman '"mod/a.cyr"'
mb M4
grep -qF "error:mod/a.cyr:3:23: undefined variable 'undefined_in_a'" "$W/m.out" \
    || { fail "M4 a diagnostic in a module (past an include in its text) names it and its own line: $(grep -m1 error "$W/m.out")"; }
printf 'fn fa(): i64 { return 1; }\ninclude "lib/syscalls.cyr" junk\nfn ga(): i64 { return fa(); }\n' > "$M/mod/a.cyr"
mb M5
grep -qF "error:mod/a.cyr:2:28: expected the end of the line after an include's file name" "$W/m.out" \
    || { fail "M5 a preprocessor diagnostic in a module names it: $(grep -m1 error "$W/m.out")"; }
printf 'fn fa(): i64 { return 1; }\nfn ga(): i64 { return fa(); }\n' > "$M/mod/a.cyr"
printf 'fn sup(): i64 { return undefined_in_sup; }\n' > "$M/support/s.cyr"
printf 'syscall(60, 0);\n' > "$M/tests/t.tcyr"
mman '"mod/a.cyr"' '"support/s.cyr"'
RC=0; ( cd "$M" && cy cyrius test tests/t.tcyr ) > "$W/m.out" 2>&1 || RC=$?
ROWS=$((ROWS + 1))
grep -qF "error:support/s.cyr:1:24: undefined variable 'undefined_in_sup'" "$W/m.out" \
    || { fail "M6 a diagnostic in a [test] module names it: rc $RC, $(grep -m1 error "$W/m.out")"; }
[ "$FAIL" = "$x" ] && echo "  ok axis 4: [build] / [test] modules are files — --strict refuses a public fn in two modules (or a module and the entry) naming both; their diagnostics name the module and its line"

if [ "$FAIL" -ne 0 ]; then echo "FAIL: duplicate_fn_across_files_strict: $FAIL check(s) red across $ROWS rows"; exit 1; fi
echo "PASS: duplicate_fn_across_files_strict — $ROWS rows: one public fn in two files (a [build] / [test] module is one) is refused under --strict / [build] strict, naming both; the default and one-file redefinitions keep the warning"
exit 0
