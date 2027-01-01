#!/bin/sh
# tests/gates/frontend/release_switch.sh — 6.8.8
#
# HOW AN OPTIMIZED BUILD IS ASKED FOR (the user's E5; agent default b17): CYRIUS_RELEASE=1, or a line `#release` in the
# ENTRY file's leading block. Both are read once, in the shared PREPROCESS, where CYRIUS_BOUNDS and `#bounds` are
# (src/frontend/lex/pp/preprocess.cyr `_bnd_setup`), and go to the backend (`_fz_knobs`). The variable beats the line.
# x86_64 Linux, Intel macOS and agnos have the pass that writes whole fns again; every other output takes the switch and
# is built as without it, without a message. (What the pass writes: codegen/fn_written.sh. The CLI's `--release` and
# `[build] release`: toolchain/build_config_precedence.sh.)
#
# ROWS
#   V <compiler>   every compiler that this box can run: CYRIUS_RELEASE=1 and the line give one image, `0` and an empty
#                  one the plain one, `0` beats the line, another value is refused by name with no output. The image of 1
#                  is another one than the plain one for cycc alone; no row has a message.
#   O <output>     cycc's outputs: another image with the switch for Linux, a PIE, CYRIUS_DCE=1, Intel macOS and agnos;
#                  the same image and messages for Windows, an EFI program, `kernel;`, `object;` and `shared;`.
#   L <place>      where the line is honoured: line 1, behind comments, blanks, an include and `#bounds`, with a comment
#                  or a carriage return behind it.
#   C <text>       what stays the comment that it was: `#release` with a text behind it, a longer word, `# release`, and
#                  the bytes inside a string.
#   P <place>      where it is refused by name, at its line: behind a declaration, behind a #define, inside an #ifdef, in
#                  an included file, and above the entry's own lines (a `[build] modules` file).
#   F <value>      CYRIUS_FZ, the knob of the tests, beats the switch: 0 is the plain image though 1 is asked for, 1 the
#                  other one though 0 is.
#   E <case>       no fn is written where no program comes out: behind an error, and with --syntax-only.
#
# mutant: line_not_read src/frontend/lex/pp/preprocess.cyr _rel_line "    return _bnd_bare(base, q, n, 8);" => "    return 0;" -> "L line 1"
# mutant: any_text_behind_it src/frontend/lex/pp/preprocess.cyr _rel_line "    return _bnd_bare(base, q, n, 8);" => "    return 1;" -> "C a text"
# mutant: one_switch_for_both src/frontend/lex/pp/preprocess.cyr _bnd_setup "    var rel = on >> 1;" => "    var rel = on & 1;" -> "L line 1"
# mutant: variable_not_read src/frontend/lex/pp/preprocess.cyr _bnd_setup "    if (env >= 0) { rel = env; }" => "" -> "V x86 1"
# mutant: line_beats_the_variable src/frontend/lex/pp/preprocess.cyr _bnd_setup "    if (env >= 0) { rel = env; }" => "    if (env > 0) { rel = env; }" -> "V x86 line, 0"
# mutant: included_line_is_text src/frontend/lex/pp/preprocess.cyr _bnd_inc_line "    if (k == 0) { return 0 - 1; }" => "    if (k != 1) { return 0 - 1; }" -> "P an included file"
# mutant: named_as_the_other_one src/frontend/lex/pp/preprocess.cyr _bnd_refuse_place "    if (k == 1) { PRSTR(\"#bounds\"); }" => "    if (k > 0) { PRSTR(\"#bounds\"); }" -> "P behind a declaration"
# mutant: kernels_too src/backend/x86/fixup.cyr _fz_here "if (_TARGET_PE == 1 || L64(S + 0x18FCA0) != 0)" => "if (_TARGET_PE == 1)" -> "O kernel;"
# mutant: written_behind_an_error src/backend/x86/fixup.cyr _fz_here "_had_error != 0 || " => "" -> "E an error"
# mutant: written_for_a_syntax_check src/backend/x86/fixup.cyr _fz_here " || _syntax_only != 0" => "" -> "E --syntax-only"
# mutant: switch_beats_the_knob src/backend/x86/fixup.cyr _fz_knobs "    if (e == 0) { e = 48 + rel; }" => "    if (e < 49) { e = 48 + rel; }" -> "F 0"
# CHANGELOG [6.8.8]
set -u
ulimit -c 0
G=release_switch
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: $G: no root"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC=$PWD/$CC ;; esac
cd "$ROOT" || { echo "FAIL: $G: cannot cd to $ROOT"; exit 1; }
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
unset CYRIUS_RELEASE CYRIUS_FZ CYRIUS_FZ_OFF CYRIUS_FZ_CAP CYRIUS_FZ_FROM CYRIUS_FZ_ROOM CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_POISON
unset CYRIUS_DCE CYRIUS_PIE CYRIUS_MACHO CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI CYRIUS_TARGET_AGNOS CYRIUS_KERNEL
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

# one program, its first line apart: a comment of the same length, or the line
body='fn add(a, b): i64 {
    var s = 0;
    var i = 0;
    while (i < b) { s = s + a * i; i = i + 1; }
    return s;
}
var got = add(3, 5);'
printf '%s\n' "$body" > "$T/body"
{ echo '# elease'; cat "$T/body"; } > "$T/p.cyr"
{ echo '#release'; cat "$T/body"; } > "$T/l.cyr"

# img <name> <compiler> <source> <env...>: the image in $T/<name>, the messages in $T/<name>.e; its exit in rc
img() {
    _n=$1; _c=$2; _s=$3; shift 3
    rc=0; env "$@" "$_c" < "$_s" > "$T/$_n" 2> "$T/$_n.e" || rc=$?
}
# same <row> <name> <name>: both compiled, and image and messages are the same; other: the images alone differ
same() {
    if [ "$rc" = 0 ] && [ -s "$T/$2" ] && cmp -s "$T/$2" "$T/$3" && cmp -s "$T/$2.e" "$T/$3.e"; then ok "$1"
    else bad "$1: rc $rc, $(wc -c < "$T/$2") bytes for $(wc -c < "$T/$3"), not the same: $(sed -n 1p "$T/$2.e")"; fi
}
other() {
    if [ "$rc" = 0 ] && [ -s "$T/$2" ] && ! cmp -s "$T/$2" "$T/$3" && cmp -s "$T/$2.e" "$T/$3.e"; then ok "$1"
    else bad "$1: rc $rc, $(wc -c < "$T/$2") bytes, not another image with the same messages: $(sed -n 1p "$T/$2.e")"; fi
}

# ── V: every compiler ────────────────────────────────────────────────────────────────────────
mkdir "$T/cc"
drv_legs "$T/cc" here || { echo "FAIL: $G: $DRV_WHY"; exit 1; }
n=0
while IFS='|' read -r l c d; do
    n=$((n + 1))
    img a "$c" "$T/p.cyr" A=0
    if [ "$rc" != 0 ] || [ ! -s "$T/a" ]; then bad "V $l: the program does not compile: $(sed -n 1p "$T/a.e")"; continue; fi
    img b "$c" "$T/p.cyr" CYRIUS_RELEASE=1
    if [ "$l" = x86 ]; then other "V $l 1" b a; else same "V $l 1" b a; fi
    img r "$c" "$T/l.cyr" A=0;                same "V $l line" r b
    img r "$c" "$T/l.cyr" CYRIUS_RELEASE=0;   same "V $l line, 0" r a
    img r "$c" "$T/p.cyr" CYRIUS_RELEASE=0;   same "V $l 0" r a
    img r "$c" "$T/p.cyr" CYRIUS_RELEASE=;    same "V $l empty" r a
    img r "$c" "$T/p.cyr" CYRIUS_RELEASE=yes
    if [ "$rc" = 1 ] && [ ! -s "$T/r" ] && grep -qx 'error: CYRIUS_RELEASE must be 0 or 1 (or unset): yes' "$T/r.e"; then ok "V $l yes"
    else bad "V $l yes: rc $rc, $(wc -c < "$T/r") bytes, not refused by name: $(sed -n 1p "$T/r.e")"; fi
done < "$T/cc/legs"
sed 's/^/  SKIP (named): V /' "$T/cc/legs.skip"; skips=$(grep -c . "$T/cc/legs.skip" || true)
if [ "$n" -ge 4 ]; then ok "V $n compilers"; else bad "V: $n compilers ran, not 4 or more"; fi

# ── O: what cycc writes ──────────────────────────────────────────────────────────────────────
out() {      # <other|same> <name> <source> <env>
    img a "$CC" "$3" "$4"; [ "$rc" = 0 ] || bad "O $2: it does not compile: $(sed -n 1p "$T/a.e")"
    img b "$CC" "$3" "$4" CYRIUS_RELEASE=1; "$1" "O $2" b a
}
out other Linux "$T/p.cyr" A=0
out other 'a PIE' "$T/p.cyr" CYRIUS_PIE=1
out other 'CYRIUS_DCE=1' "$T/p.cyr" CYRIUS_DCE=1
out other 'Intel macOS' "$T/p.cyr" CYRIUS_MACHO=1
out other agnos "$T/p.cyr" CYRIUS_TARGET_AGNOS=1
out same Windows "$T/p.cyr" CYRIUS_TARGET_WIN=1
out same 'an EFI program' "$T/p.cyr" CYRIUS_TARGET_EFI=1
for m in kernel object shared; do
    { echo "$m;"; sed '$d' "$T/body"; } > "$T/$m.cyr"
    out same "$m;" "$T/$m.cyr" A=0
done

# ── L, C: the line, and what is a comment ────────────────────────────────────────────────────
# Each program is compiled as it is, with the switch and with CYRIUS_RELEASE=0: the image says which of the two it is.
line() {     # <release|plain> <row>; the program in $T/x.cyr
    img on "$CC" "$T/x.cyr" CYRIUS_RELEASE=1 CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1
    img off "$CC" "$T/x.cyr" CYRIUS_RELEASE=0 CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1
    img r "$CC" "$T/x.cyr" CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1
    if cmp -s "$T/on" "$T/off"; then bad "$2: the switch makes no other image"; return; fi
    case $1 in release) w=on ;; *) w=off ;; esac
    if [ "$rc" = 0 ] && [ -s "$T/r" ] && cmp -s "$T/r" "$T/$w"; then ok "$2"
    else bad "$2: rc $rc, not the $1 build: $(grep -m1 '^error' "$T/r.e")"; fi
}
echo 'fn inc_one(x): i64 { return x + 1; }' > "$T/inc.cyr"
cp "$T/l.cyr" "$T/x.cyr"; line release "L line 1"
{ printf '# a\n\n  # b\ninclude "%s/inc.cyr"\n#bounds\n  #release\n' "$T"; cat "$T/body"; } > "$T/x.cyr"; line release "L behind comments, an include and #bounds"
{ echo '#release   # why'; cat "$T/body"; } > "$T/x.cyr"; line release "L a comment behind it"
{ printf '#release\t\r\n'; cat "$T/body"; } > "$T/x.cyr"; line release "L a carriage return"
{ echo '#release notes: 1.4'; cat "$T/body"; } > "$T/x.cyr"; line plain "C a text behind it"
{ echo '#releases'; cat "$T/body"; echo '#release_2'; } > "$T/x.cyr"; line plain "C a longer word"
{ echo '# release'; cat "$T/body"; } > "$T/x.cyr"; line plain "C a blank before it"
{ printf 'var s = "\n#release\n";\n'; cat "$T/body"; } > "$T/x.cyr"; line plain "C inside a string"

# ── P: refused by name ───────────────────────────────────────────────────────────────────────
MSG="#release must sit in the entry file's leading block (before any declaration, statement, #define or #if) - it switches the whole program; or use --release / CYRIUS_RELEASE=1 / [build] release"
place() {    # <row> <where>; the program in $T/x.cyr
    img r "$CC" "$T/x.cyr" CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1
    if [ "$rc" = 1 ] && [ ! -s "$T/r" ] && [ "$(grep -c '^error' "$T/r.e")" = 1 ] && grep -qxF "error:$2: $MSG" "$T/r.e"; then ok "P $1"
    else bad "P $1: rc $rc, $(wc -c < "$T/r") bytes, not one error at $2: $(grep -m1 '^error' "$T/r.e")"; fi
}
{ echo 'var a = 1;'; echo '#release'; cat "$T/body"; } > "$T/x.cyr"; place "behind a declaration" '<source>:2:1'
{ echo '#define A 1'; echo '#release'; cat "$T/body"; } > "$T/x.cyr"; place "behind a #define" '<source>:2:1'
{ echo '#ifdef CYRIUS_ARCH_X86'; echo '  #release'; echo '#endif'; cat "$T/body"; } > "$T/x.cyr"; place "inside an #ifdef" '<source>:2:3'
{ echo '# of a library'; echo '#release'; cat "$T/inc.cyr"; } > "$T/inc2.cyr"
{ echo "include \"$T/inc2.cyr\""; cat "$T/body"; } > "$T/x.cyr"; place "an included file" "$T/inc2.cyr:2:1"
{ echo '#release'; cat "$T/inc.cyr"; echo '#@srcline 1'; cat "$T/body"; } > "$T/x.cyr"; place "above the entry's own lines" '<source>:1:1'

# ── F, E: the tests' knob; no program, no work ───────────────────────────────────────────────
img a "$CC" "$T/p.cyr" A=0; img b "$CC" "$T/p.cyr" CYRIUS_RELEASE=1
img r "$CC" "$T/l.cyr" CYRIUS_RELEASE=1 CYRIUS_FZ=0; same "F 0" r a
img r "$CC" "$T/l.cyr" CYRIUS_RELEASE=0 CYRIUS_FZ=1; same "F 1" r b
img r "$CC" "$T/l.cyr" CYRIUS_FZ=; same "F empty" r b
img r "$CC" "$T/p.cyr" CYRIUS_FZ=3; k=$(grep -c '^fz: fn ' "$T/r.e" || true)
{ echo 'fn bad(): i64 { return nowhere_xq; }'; cat "$T/body"; } > "$T/x.cyr"
img r "$CC" "$T/x.cyr" CYRIUS_FZ=3; e=$(grep -c '^fz: fn ' "$T/r.e" || true)
if [ "$k" -ge 1 ] && [ "$rc" = 1 ] && [ "$e" = 0 ]; then ok "E an error: no fn is written behind it"; else bad "E an error: rc $rc, $e fns read behind it ($k in the program without it)"; fi
rc=0; CYRIUS_FZ=3 "$CC" --syntax-only < "$T/p.cyr" > "$T/r" 2> "$T/r.e" || rc=$?; e=$(grep -c '^fz: fn ' "$T/r.e" || true)
if [ "$k" -ge 1 ] && [ "$rc" = 0 ] && [ "$e" = 0 ]; then ok "E --syntax-only: no fn is written"; else bad "E --syntax-only: rc $rc, $e fns read"; fi

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL: $G: $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows red"; exit 1; fi
if [ "$skips" -ne 0 ]; then echo "SKIP: $G: $skips compiler(s) cannot run here (named above), $GATE_ROWS rows green (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G: $GATE_ROWS rows, an optimized build is asked for by CYRIUS_RELEASE=1 or a line #release"
