#!/bin/sh
# tests/gates/toolchain/coverage_exec_by_declaration.sh — 6.7.22 (test-suite pass E)
#
# `cyrius coverage --exec` COUNTS A FN FOR THE DECLARATION THAT RAN: ITS FILE AND ITS LINE, NOT ITS
# NAME.
#
# WHY. The instrumented program's record names a file, a line and a fn; the CLI kept the name. So a
# run of lib/alloc.cyr marked the alloc_macos, alloc_windows, alloc_agnos and alloc_cx fns of the
# same names executed, and the arm of an `#ifdef` pair the host compiled marked the other. On this
# repo's own `--full` run 450 of 6,602 public fns read as executed on a host that compiled none of
# them (2,115 by name, 1,665 by declaration), and a `--min` gate passed on them. A key made of the
# path must then read every spelling of one path as one file, which the name never had to.
#
# ROWS (x86_64 Linux; the hardware legs run X1 / X2 of coverage_exec_cli.sh over the same reader)
#   D1  a fn two files declare, one per platform: the file this host compiled is executed, the
#       other is not, -v says a twin ran, and the report counts the twins and names the host
#   D2  the two `#ifdef` arms of ONE file: the arm that ran counts, the other does not
#   D3  one file, however it is spelled: `./src/a.cyr`, `src/./a.cyr`, `src//a.cyr`, a `..` path, an
#       absolute path, a name beside the entry; and the tree measured as an absolute directory. A
#       symlinked source, by either path; one under a symlinked directory; a bundle through a link; a
#       `..` behind a link, which is another file; a source a later run put there anew
#   D4  a `lib/` path the working directory lacks is the toolchain's copy, not a lib/ beside the entry
#   D5  the project's own bundle: a fn entered in dist/<pkg>.cyr counts for the module that declares
#       it, an arm for that arm. The module is its PATH: two with one basename, in either order, and a
#       file of a listed one's name outside the list, keep apart. A profile's bundle and a `--modular`
#       file too; a module line quoted in a module's text opens none; a bundle whose module lines are not
#       its list's counts for nothing, and says so
#   D6  a VENDORED bundle (lib/) with a module named as one here is another package's: it counts for
#       nothing
#   D7  a `[build] modules` file is measured as its own file
#   D8  a generic instance, an `async fn`, a `const fn`, an `#inline` fn and a `pub fn` of a
#       `private` file each count for their declaration
#   D9  `#naked: not instrumented` is said of the declaration the run compiled, not of its twin
#   D10 --min gates on the declarations; a run with no twin prints no twin line
#   D11 this repo's lib/: a program that allocates enters lib/alloc.cyr, and leaves every fn of
#       lib/alloc_macos.cyr, lib/alloc_windows.cyr, lib/alloc_agnos.cyr and lib/alloc_cx.cyr
#       unexecuted
#   M1  a fn below `mod net;` is `net_<fn>`: a test that calls `net_dial(..)`, and one that writes
#       `use net.ring;` and calls `ring(..)`, reference it; a miss is listed by the name a test must
#       write; a fn above the `mod` line, and one below a second `mod`, go by theirs; --per-entry too
#   M2  the same fns executed, in the file and through the project's bundle
#   M3  a `mod` that does not open its line (after a var, an enum, a one-line fn, the `}` of a longer one),
#       one whose name is on the next line, two on one line: referenced, executed, and in the bundle
#   M4  every fn of a line (D-a14): the filed files; three on a line, one after a `}`, one whose `fn` is a
#       line above its name; two of one name below two `mod`s of the line; one whose name ends another's:
#       each referenced, executed, and in the bundle, for its own declaration
#   M5  two `#ifdef` arms that each close the body end no `mod` (read as one text, the second's `return`
#       is a top-level statement), so the two `dial` of the line below are `net_dial` and `dial`; in the
#       second module of a bundle too, whose arms are read where its text stands in the bundle's
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/coverage_exec_by_declaration.sh`):
# mutant: by_name cbt/quality.cyr _covx_hit "    return _covx_has(set, owner, 35, k, str_data(bare), str_len(bare));" => "    return _src_ids_has(_covx_names, str_data(sym), str_len(sym));" -> "D1 the other platform's file"
# mutant: no_line cbt/quality.cyr _covx_key "    o = o + fmt_int_buf(num, _covx_kb + o);" => "    if (sep == 35) { o = o + fmt_int_buf(num, _covx_kb + o); }" -> "D2 the arm that did not run"
# mutant: raw_path cbt/quality.cyr _covx_path "if (m == 1 && load8(a + s) == 46) { continue; }" => "" -> "D3 ./src/a.cyr, a new file"
# mutant: no_ident cbt/quality.cyr _covx_key_of "if (_st_ident(p, &id) != 0) { return k; }" => "if (k != 0) { return k; }" -> "D3 a symlinked source"
# mutant: by_text cbt/quality.cyr _covx_key_of "        k = str_data(str_builder_build(sb));" => "" -> "D3 a .. behind a symlinked directory"
# mutant: no_beside cbt/quality.cyr _covx_opened "if (file_exists(b) == 1) { return b; }" => "" -> "D3 beside the entry"
# mutant: no_store cbt/quality.cyr _covx_opened "if (file_exists(make_path(slot, f)) == 1) { return f; }" => "" -> "D4 a lib/ beside the entry"
# mutant: no_bundle cbt/quality.cyr _covx_record "if (bf != 0) {" => "if (bf < 0) {" -> "D5 the bundle's fns"
# mutant: by_basename cbt/quality.cyr _covx_owner "_covx_key_of(p)" => "_path_base(p)" -> "D5 two modules of one basename"
# mutant: any_order cbt/quality.cyr _covx_bundle_index "if (fits == 0 || next != vec_len(modules)) {" => "if (fits == 2) {" -> "D5 a bundle older than its list"
# mutant: quoted cbt/quality.cyr _covx_bundle_index "own = _covx_markers(m);" => "own = 0;" -> "D5 a module line quoted"
# mutant: no_mod cbt/srcscan.cyr _src_mod_push "    vec_push(w.mods, m);" => "" -> "M1 a mod file's references"
# mutant: mod_opens cbt/srcscan.cyr _src_item "if (k == SRC_W_MOD) {" => "if (k == SRC_W_MOD && _src_opens_line(b, s) == 1) {" -> "M3 a mod after another item"
# mutant: mod_once cbt/srcscan.cyr _src_mod_item "    _src_go(w, e);" => "    _src_go(w, _src_line_end(b, e, w.len));" -> "M3 a mod after another item"
# mutant: opens_line cbt/srcscan.cyr _src_fn_item "if (at < 0) {" => "if (at < 0 || _src_opens_line(w.buf, s) == 0) {" -> "M4 the filed files"
# mutant: name_line cbt/srcscan.cyr _src_found "    _src_go(w, s);" => "    _src_go(w, at);" -> "M4 every fn of a line"
# mutant: no_name cbt/quality.cyr _covx_bundle_at "{ return f; }" => "{ best = best; }" -> "M4 ... through the project's bundle"
# mutant: any_tail cbt/quality.cyr _covx_bundle_at "if (l < nl && load8(nm + nl - l - 1) != 95) { continue; }" => "" -> "M4 ... through the project's bundle"
# mutant: short_tail cbt/quality.cyr _covx_bundle_at "if (l > nl || l <= bl) { continue; }" => "if (l > nl) { continue; }" -> "M4 ... through the project's bundle"
# mutant: arms_at cbt/srcscan.cyr _src_cond_at "(vec_get(w.ev, w.evi) >> 2) - w.base" => "vec_get(w.ev, w.evi) >> 2" -> "M5 ... through the project's bundle"
# mutant: no_use cbt/quality.cyr _cov_named "    return _src_ids_has(set, str_data(bare), str_len(bare));" => "    return 0;" -> "M1 a mod file's references"
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=coverage_exec_by_declaration
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
case "$(uname -s)-$(uname -m)" in Linux-x86_64) ;; *) echo "SKIP: $G: the rows name x86_64 Linux's own arms"; exit 77 ;; esac
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
. "$ROOT/tests/gates/gate.inc"

"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" && [ -s "$W/cyrius" ] \
    || { echo "FAIL: $G: cbt/cyrius.cyr does not build: $(grep -m1 '^error' "$W/build.err")"; exit 1; }
chmod +x "$W/cyrius"
# the toolchain home as an install lays it out: lib/ is the slot of the compiler's own version, where
# it looks for a lib/ include the working directory lacks
SLOT="versions/$(sed -n 's/^var _VERSION_TOOLCHAIN *= "\(.*\)";$/\1/p' src/version_str.cyr)"
[ "$SLOT" != versions/ ] || { echo "FAIL: $G: src/version_str.cyr names no toolchain version"; exit 1; }
mkdir -p "$W/home/bin" "$W/home/$SLOT" "$W/tmp"
cp "$CC" "$W/home/bin/cycc" && chmod +x "$W/home/bin/cycc"
cp -R lib "$W/home/$SLOT/lib"
ln -s "$SLOT/lib" "$W/home/lib"

# proj <name> — an empty project $P (src/, programs/, one .tcyr that enters nothing)
proj() {
    P="$W/$1"
    mkdir -p "$P/src" "$P/programs" "$P/tests/tcyr"
    printf '[package]\nname = "%s"\nversion = "0.1.0"\n' "$1" > "$P/cyrius.cyml"
    printf 'syscall(60, 0);\n' > "$P/tests/tcyr/t.tcyr"
}
# cov <args...> — the tree CLI's `coverage` in $P: stdout $W/out, stderr $W/err, status RC
cov() {
    RC=0
    ( cd "$P" && env -u CYRIUS_COVERAGE -u CYRIUS_COVERAGE_FILE -u CYRIUS_TEST_TIMEOUT -u CYRIUS_BOUNDS -u CYRIUS_DCE \
        -u CYRIUS_DEFINES -u CYRIUS_LOCAL -u CYRIUS_LIB_OVERLAY TMPDIR="$W/tmp" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 \
        timeout 600 "$W/cyrius" coverage "$@" ) > "$W/out" 2> "$W/err" || RC=$?
}
# ran <n>/<m>: rc 0 and exactly that executed figure
ran() { [ "$RC" = 0 ] && grep -q "^  Functions executed: $1 (" "$W/out"; }
# miss <path: name>: the -v list holds that line, whatever it adds after the name
miss() { sed -n '/^-- Unexecuted (/,$p' "$W/out" | grep -q "^  $1\\(  (.*\\)\\{0,1\\}\$"; }
got() { echo "(rc $RC; $(grep -m1 'Functions executed' "$W/out" | sed 's/  \[.*//; s/^ *//'); misses: $(sed -n '/^-- Unexecuted (/,$p' "$W/out" | grep '^  ' | sed 's/^ *//' | tr '\n' ';')) $(grep -m1 '^error\|FAIL' "$W/err")"; }

# ── D1 D2 D9 D10: platform files and arms ─────────────────────────────────────────────────────────
proj plat
cat > "$P/src/plat.cyr" <<'EOF'
#ifdef CYRIUS_TARGET_LINUX
include "src/plat_linux.cyr"
#endif
#ifdef CYRIUS_TARGET_WIN
include "src/plat_win.cyr"
#endif
EOF
printf 'fn p_open(): i64 { return 1; }\n#naked\nfn p_nk() { asm { 0xC3; } }\n' > "$P/src/plat_linux.cyr"
printf 'fn p_open(): i64 { return 2; }\n#naked\nfn p_nk() { asm { 0xC3; } }\nfn p_win(): i64 { return 2; }\n' > "$P/src/plat_win.cyr"
cat > "$P/src/arms.cyr" <<'EOF'
var text = "a string
over three
lines";
#ifdef CYRIUS_TARGET_WIN
fn arm(): i64 { return 2; }
#endif
#ifndef CYRIUS_TARGET_WIN
fn arm(): i64 { return 1; }
#endif
EOF
printf 'include "src/plat.cyr"\ninclude "src/arms.cyr"\nvar r = p_open() + arm() - 2;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
cov --exec=programs/a_test.cyr -v
if ran 2/7 && grep -q '^  plat_linux.cyr  .* 1/2 executed$' "$W/out"; then ok "D1 the file this host compiled: p_open executed (2 of 7 fns in all)"
else bad "D1 the file this host compiled $(got)"; fi
if grep -q '^  plat_win.cyr  .* 0/3 executed$' "$W/out" && miss 'src/plat_win.cyr: p_open'; then ok "D1 the other platform's file: its p_open is unexecuted"
else bad "D1 the other platform's file $(got)"; fi
if grep -qxF '  src/plat_win.cyr: p_open  (a twin: another declaration of this name ran)' "$W/out" \
    && grep -qxF '  Platform twins not run on this host (x86_64 Linux): 2  [unexecuted, while another declaration of the same name ran]' "$W/out" \
    && grep -qxF '  src/plat_win.cyr: p_win' "$W/out"; then ok "D1 the twins are marked under -v, counted, and the host is named"
else bad "D1 the twins' line and mark $(got)"; fi
if grep -q '^  arms.cyr  .* 1/2 executed$' "$W/out" && [ "$(grep -c '^  src/arms.cyr: arm  (a twin' "$W/out")" = 1 ]; then ok "D2 the arm that did not run is unexecuted, the one that did counts"
else bad "D2 the arm that did not run $(got)"; fi
if grep -qxF '  src/plat_linux.cyr: p_nk  (#naked: not instrumented)' "$W/out" && grep -qxF '  src/plat_win.cyr: p_nk' "$W/out"; then ok "D9 #naked is said of the declaration compiled, not of its twin"
else bad "D9 #naked $(got)"; fi
cov --exec=programs/a_test.cyr --min 40
if [ "$RC" = 1 ] && grep -qx 'coverage gate FAILED: 28% executed < --min 40%' "$W/err"; then ok "D10 --min 40 fails on 2 of 7 declarations (4 of 7 by name would pass)"
else bad "D10 --min $(got) $(cat "$W/err")"; fi

# ── D3: the spellings ─────────────────────────────────────────────────────────────────────────────
# spell <label> <entry> <include path> [VAR=VALUE]: one entry including src/a.cyr by that path
spell() {
    proj "sp$GATE_ROWS$GATE_FAILS"
    mkdir -p "$P/src/in" "$P/$(dirname "$2")"
    printf 'fn a_one(): i64 { return 1; }\n' > "$P/src/a.cyr"
    printf 'include "%s"\nvar r = a_one() - 1;\nsyscall(60, r);\n' "$(printf '%s' "$3" | sed "s|@P|$P|")" > "$P/$2"
    [ -z "${4:-}" ] || export "$4"
    cov "--exec=$2" -v $5
    [ -z "${4:-}" ] || unset "${4%%=*}"
    if ran 1/1 && ! grep -q 'Platform twins' "$W/out"; then ok "$1"; else bad "$1 $(got)"; fi
}
spell "D3 ./src/a.cyr" programs/x_test.cyr ./src/a.cyr "" ""
spell "D3 src/./a.cyr" programs/x_test.cyr src/./a.cyr "" ""
spell "D3 src//a.cyr" programs/x_test.cyr src//a.cyr "" ""
spell "D3 src/in/../a.cyr (parent includes allowed)" programs/x_test.cyr src/in/../a.cyr CYRIUS_ALLOW_PARENT_INCLUDES=1 ""
spell "D3 an absolute include path (allowed)" programs/x_test.cyr @P/src/a.cyr CYRIUS_ALLOW_ABSOLUTE_INCLUDES=1 ""
spell "D3 the tree measured as an absolute directory" programs/x_test.cyr src/a.cyr "" "$W/sp$GATE_ROWS$GATE_FAILS/src"
# beside the entry: a flat project ('.' is measured), the entry and its helper in tools/
proj beside
rm -r "$P/src"
mkdir "$P/tools"
printf 'fn side(): i64 { return 6; }\n' > "$P/tools/side.cyr"
printf 'include "side.cyr"\nvar r = side() - 6;\nsyscall(60, r);\n' > "$P/tools/b_test.cyr"
cov --exec=tools/b_test.cyr -v
if ran 1/1; then ok "D3 beside the entry: include \"side.cyr\" from tools/ is ./tools/side.cyr"; else bad "D3 beside the entry $(got)"; fi

# links: one file under two paths
proj link
mkdir "$P/real"
printf 'fn one(): i64 { return 1; }\n' > "$P/real/s.cyr"
ln -s ../real/s.cyr "$P/src/s.cyr"
printf 'include "real/s.cyr"\nvar r = one() - 1;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
cov --exec=programs/a_test.cyr -v
if ran 1/1 && ! grep -q 'Platform twins' "$W/out"; then ok "D3 a symlinked source, the program including its target"; else bad "D3 a symlinked source $(got)"; fi
sed -i 's|real/s.cyr|src/s.cyr|' "$P/programs/a_test.cyr"
cov --exec=programs/a_test.cyr -v real
if ran 1/1; then ok "D3 ... and the target measured, the program including the link"; else bad "D3 a symlinked source's target $(got)"; fi
proj linkdir
mv "$P/src" "$P/code"
ln -s code "$P/src"
printf 'fn one(): i64 { return 1; }\n' > "$P/code/s.cyr"
printf '\n[lib]\nmodules = ["src/s.cyr"]\n' >> "$P/cyrius.cyml"
printf 'include "code/s.cyr"\nvar r = one() - 1;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
cov --exec=programs/a_test.cyr -v
if ran 1/1; then ok "D3 a source under a symlinked directory"; else bad "D3 a source under a symlinked directory $(got)"; fi
( cd "$P" && TMPDIR="$W/tmp" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 "$W/cyrius" distlib ) > /dev/null 2>&1 || true
ln -s dist "$P/out"
sed -i 's|code/s.cyr|out/linkdir.cyr|' "$P/programs/a_test.cyr"
cov --exec=programs/a_test.cyr -v
if [ -s "$P/dist/linkdir.cyr" ] && ran 1/1; then ok "D3 the project's bundle through a symlinked directory"; else bad "D3 the bundle through a symlinked directory $(got)"; fi
proj linkup
mkdir -p "$P/other/sub"
ln -s ../other/sub "$P/src/in"
printf 'fn a_one(): i64 { return 2; }\n' > "$P/other/a.cyr"
printf 'fn a_one(): i64 { return 1; }\n' > "$P/src/a.cyr"
printf 'include "src/in/../a.cyr"\nvar r = a_one() - 2;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
export CYRIUS_ALLOW_PARENT_INCLUDES=1
cov --exec=programs/a_test.cyr -v
unset CYRIUS_ALLOW_PARENT_INCLUDES
# the run exits 0 only when other/a.cyr's a_one (2) ran
if ran 0/1; then ok "D3 a .. behind a symlinked directory is the file it opens, not src/a.cyr"; else bad "D3 a .. behind a symlinked directory $(got)"; fi
# the second program puts src/a.cyr there anew (an editor's save): the first one's record still names it
proj anew
printf 'fn a_one(): i64 { return 1; }\n' > "$P/src/a.cyr"
cp "$P/src/a.cyr" "$P/a.new"
printf 'include "./src/a.cyr"\nvar r = a_one() - 1;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
printf 'include "lib/syscalls.cyr"\nvar r = sys_rename("a.new", "src/a.cyr");\nsyscall(60, r);\n' > "$P/programs/b_test.cyr"
cov '--exec=programs/*_test.cyr' -v
if [ ! -e "$P/a.new" ] && ran 1/1; then ok "D3 ./src/a.cyr, a new file by the end of the corpus"; else bad "D3 ./src/a.cyr, a new file by the end of the corpus $(got)"; fi

# ── D4: a lib/ path the working directory lacks is the toolchain's ────────────────────────────────
proj store
rm -r "$P/src"
mkdir -p "$P/tools/lib"
printf 'fn zz_one(): i64 { return 1; }\n' > "$W/home/lib/zz_own.cyr"
printf 'fn zz_one(): i64 { return 2; }\n' > "$P/tools/lib/zz_own.cyr"
printf 'include "lib/zz_own.cyr"\nvar r = zz_one() - 1;\nsyscall(60, r);\n' > "$P/tools/c_test.cyr"
cov --exec=tools/c_test.cyr -v
# the run exits 0 only when the toolchain's zz_one (1) ran
if ran 0/1; then ok "D4 a lib/ beside the entry is not what lib/zz_own.cyr opened: the toolchain's copy ran"; else bad "D4 a lib/ beside the entry $(got)"; fi
rm -f "$W/home/lib/zz_own.cyr"
cov --exec=tools/c_test.cyr -v
[ "$RC" = 1 ] && grep -q 'FAIL: tools/c_test.cyr (exit 1)' "$W/err" && grep -q '^  Functions executed: 1/1' "$W/out" \
    && ok "D4 without the toolchain's copy the one beside the entry runs, and counts" || bad "D4 without the toolchain's copy $(got)"

# ── D5 D6: bundles ────────────────────────────────────────────────────────────────────────────────
proj bun
mkdir "$P/lib"
printf '\n[lib]\nmodules = ["src/one.cyr", "src/two.cyr"]\n' >> "$P/cyrius.cyml"
cat > "$P/src/one.cyr" <<'EOF'
include "src/two.cyr"


#ifdef CYRIUS_TARGET_WIN
fn arm(): i64 { return 2; }
#endif
#ifndef CYRIUS_TARGET_WIN
fn arm(): i64 { return 1; }
#endif


fn one_f(): i64 { return 1; }
fn one_dead(): i64 { return 1; }
EOF
printf 'fn two_f(): i64 { return 2; }\nfn util_f(): i64 { return 2; }\n' > "$P/src/two.cyr"
printf 'include "dist/bun.cyr"\nvar r = arm() + one_f() + two_f() - 4;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
printf '# v.cyr -- bundled distribution\n# Generated by: cyrius distlib\n\n# --- two.cyr ---\n\nfn v_f(): i64 { return util_f(); }\nfn util_f(): i64 { return 9; }\n' > "$P/lib/v.cyr"
printf 'include "lib/v.cyr"\nvar r = v_f() - 9;\nsyscall(60, r);\n' > "$P/programs/v_test.cyr"
# dist <args...> — `cyrius distlib` in $P. The bundle is written before its sidecar, which needs the cross
# compilers: only the bundle is used, so its status is not read
dist() { ( cd "$P" && TMPDIR="$W/tmp" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 "$W/cyrius" distlib "$@" ) > "$W/out" 2> "$W/err" || true; }
dist
grep -qx '# --- two.cyr ---' "$P/dist/bun.cyr" 2>/dev/null && ! grep -q '^include' "$P/dist/bun.cyr" \
    || bad "D5 premise: cyrius distlib wrote no dist/bun.cyr with its module lines ($(grep -m1 '^error' "$W/err"))"
cov --exec=programs/a_test.cyr -v
if ran 3/6 && miss 'src/one.cyr: one_dead' && miss 'src/two.cyr: util_f' && [ "$(grep -c '^  src/one.cyr: arm  (a twin' "$W/out")" = 1 ]; then
    ok "D5 the bundle's fns count for src/one.cyr and src/two.cyr, one arm of the two (3 of 6)"
else bad "D5 the bundle's fns $(got)"; fi
cov --exec=programs/v_test.cyr -v
if ran 0/6 && grep -q '^  src/two.cyr: util_f  (a twin' "$W/out"; then ok "D6 a vendored bundle's own two.cyr counts for nothing here"; else bad "D6 a vendored bundle $(got)"; fi

# same <label> <modules> — src/lin/plat.cyr and src/win/plat.cyr declare p_open, each for its platform;
# the program runs it through the bundle made from <modules>: the linux one ran, the other did not
same() {
    proj "same$GATE_ROWS"
    mkdir "$P/src/lin" "$P/src/win"
    printf '\n[lib]\nmodules = [%s]\n' "$2" >> "$P/cyrius.cyml"
    printf '#ifdef CYRIUS_TARGET_LINUX\nfn p_open(): i64 { return 1; }\n#endif\n' > "$P/src/lin/plat.cyr"
    printf '#ifdef CYRIUS_TARGET_WIN\nfn p_open(): i64 { return 2; }\n#endif\n' > "$P/src/win/plat.cyr"
    [ -z "${3:-}" ] || printf '%s\n' "$3" >> "$P/src/lin/plat.cyr"
    printf 'include "%s"\nvar r = p_open() - 1;\nsyscall(60, r);\n' "${4:-dist/$(basename "$P").cyr}" > "$P/programs/a_test.cyr"
    dist ${5:-}
    cov --exec=programs/a_test.cyr -v
    if ran 1/2 && grep -qxF '  src/win/plat.cyr: p_open  (a twin: another declaration of this name ran)' "$W/out" \
        && grep -q 'Platform twins not run on this host (x86_64 Linux): 1 ' "$W/out" && ! grep -q '^warn' "$W/err"; then ok "$1"
    else bad "$1 $(got) $(grep -m1 '^warn' "$W/err")"; fi
}
LIN='"src/lin/plat.cyr"' WIN='"src/win/plat.cyr"'
same "D5 two modules of one basename, the linux one first" "$LIN, $WIN"
same "D5 two modules of one basename, the windows one first" "$WIN, $LIN"
same "D5 a file of the listed one's name outside the list" "$LIN"
same "D5 a module line quoted in a module's own text opens no module" "$LIN, $WIN" '# --- plat.cyr ---'
# a profile's bundle, and the files of --modular (the base list is empty of them: only [lib.p] lists any)
proj prof
mkdir "$P/src/lin" "$P/src/win"
printf 'fn p_open(): i64 { return 1; }\n' > "$P/src/lin/plat.cyr"
printf 'fn p_open(): i64 { return 2; }\n' > "$P/src/win/plat.cyr"
printf 'fn own_f(): i64 { return 3; }\n' > "$P/src/own.cyr"
printf '\n[lib]\nmodules = ["src/own.cyr"]\n\n[lib.p]\nmodules = ["src/lin/plat.cyr"]\n' >> "$P/cyrius.cyml"
printf 'include "dist/prof-p.cyr"\nvar r = p_open() - 1;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
dist p
cov --exec=programs/a_test.cyr -v
if ran 1/3 && miss 'src/win/plat.cyr: p_open'; then ok "D5 a profile's bundle: its own list's module"; else bad "D5 a profile's bundle $(got)"; fi
printf 'include "dist/prof/own.cyr"\nvar r = own_f() - 3;\nsyscall(60, r);\n' > "$P/programs/a_test.cyr"
dist --modular
cov --exec=programs/a_test.cyr -v
if [ -f "$P/dist/prof/own.cyr" ] && ran 1/3 && ! miss 'src/own.cyr: own_f'; then ok "D5 a --modular file: its one module"; else bad "D5 a --modular file $(got) $(grep -m1 '^warn' "$W/err")"; fi
# the list moves on and the bundle does not: the fns it ran are nobody's, said once
P="$W/same$(ls "$W" | sed -n 's/^same\([0-9]*\)$/\1/p' | sort -n | head -1)"
sed -i 's/^modules = .*/modules = ["src\/win\/plat.cyr"]/' "$P/cyrius.cyml"
cov --exec=programs/a_test.cyr -v
if ran 0/2 && [ "$(grep -c "^warn: coverage --exec: the modules in dist/.*\.cyr are not the manifest's .modules. list" "$W/err")" = 1 ]; then
    ok "D5 a bundle older than its list counts for nothing, and a warning names it"
else bad "D5 a bundle older than its list $(got) $(grep '^warn' "$W/err")"; fi

# ── D7 D8: modules, and every kind of fn ──────────────────────────────────────────────────────────
proj kinds
printf '\n[build]\nmodules = ["src/modu.cyr"]\n' >> "$P/cyrius.cyml"
printf '# a module\nfn modu_f(): i64 { return 5; }\nfn modu_dead(): i64 { return 5; }\n' > "$P/src/modu.cyr"
cat > "$P/src/k.cyr" <<'EOF'
private
fn hidden(): i64 { return 1; }
pub fn shown(): i64 { return hidden(); }
pub const fn cf(x): i64 { return x + 1; }
#inline
pub fn il(x): i64 { return x + 1; }
pub fn gen<T>(x: T): T { return x; }
pub async fn af(x): i64 { return x + 1; }
EOF
cat > "$P/programs/a_test.cyr" <<'EOF'
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/syscalls.cyr"
include "lib/fnptr.cyr"
include "lib/async.cyr"
include "src/k.cyr"
var n = 1;
var g: f64 = gen<f64>(1.5);
var fut = af(n);
var got = future_force(fut);
var r = modu_f() + shown() + cf(n) + il(n) + got - 12;
syscall(60, r);
EOF
export CYRIUS_ASYNC=1
cov --exec=programs/a_test.cyr -v
unset CYRIUS_ASYNC
if grep -q '^  modu.cyr  .* 1/2 executed$' "$W/out" && miss 'src/modu.cyr: modu_dead'; then ok "D7 a [build] modules file is measured as itself"; else bad "D7 a [build] modules file $(got)"; fi
if grep -q '^  k.cyr  .* 5/5 executed$' "$W/out"; then ok "D8 a private file's pub fn, a const fn, an #inline fn, a generic instance and an async fn count"; else bad "D8 the kinds of fn $(got)"; fi

# ── M1 M2: a file under `mod` ─────────────────────────────────────────────────────────────────────
proj mods
printf '\n[lib]\nmodules = ["src/last.cyr", "src/m.cyr"]\n' >> "$P/cyrius.cyml"
printf 'fn last_f(): i64 { return 1; }\n' > "$P/src/last.cyr"
cat > "$P/src/m.cyr" <<'EOF'
fn above(): i64 { return 1; }
mod net;
fn dial(a): i64 { return a; }
fn ring(a): i64 { return a; }
fn hang(a): i64 { return a; }
fn main(a): i64 { return a; }
pub mod tel; fn dial(a): i64 { return a + 1; }
EOF
printf 'include "src/last.cyr"\ninclude "src/m.cyr"\nuse net.ring;\nvar r = last_f() + above() + net_dial(1) + ring(1) + tel_dial(1) - 6;\nsyscall(60, r);\n' > "$P/tests/tcyr/t.tcyr"
cov -v --per-entry
want='  src/m.cyr: net_hang;  src/m.cyr: net_main;'
miss=$(sed -n '/^-- Unreferenced (/,/^$/p' "$W/out" | grep '^  src/' | tr '\n' ';')
if [ "$RC" = 0 ] && grep -q '^  Functions referenced: 5/7 (' "$W/out" && [ "$miss" = "$want" ] \
    && grep -qx '  tests/tcyr/t.tcyr: 5 of 7 public fns' "$W/out" && grep -qx '      src/m.cyr: tel_dial' "$W/out"; then
    ok "M1 a mod file's references count by either name a test can write (5 of 7), its misses are net_hang and net_main"
else bad "M1 a mod file's references (rc $RC: $(grep -m1 'Functions referenced' "$W/out"); unreferenced '$miss', want '$want')"; fi
cov --exec -v
if ran 5/7 && miss 'src/m.cyr: net_hang' && miss 'src/m.cyr: net_main'; then ok "M2 a mod file's fns count as executed"; else bad "M2 a mod file's fns $(got)"; fi
dist
sed -i 's|^include "src/last.cyr"$|include "dist/mods.cyr"|; /^include "src\/m.cyr"$/d' "$P/tests/tcyr/t.tcyr"
cov --exec -v
if grep -q '^# --- m.cyr ---$' "$P/dist/mods.cyr" && ran 5/7; then ok "M2 ... and through the project's bundle"; else bad "M2 through the bundle $(got)"; fi

# each file opens a `mod` of its own before it declares anything, so no file's reaches another's fns
proj mods3
printf '\n[lib]\nmodules = ["src/a.cyr", "src/b.cyr", "src/c.cyr", "src/d.cyr", "src/e.cyr", "src/f.cyr"]\n' >> "$P/cyrius.cyml"
printf 'var q1 = 1; mod aa;\nfn dial(a): i64 { return a; }\n' > "$P/src/a.cyr"
printf 'enum E2 { A2; } mod bb;\nfn dial(a): i64 { return a; }\n' > "$P/src/b.cyr"
printf 'mod gg;\nfn zc(a): i64 { return a; } mod cc;\nfn dial(a): i64 { return a; }\n' > "$P/src/c.cyr"
printf 'mod hh;\nfn zd(a): i64 {\n    return a;\n} mod dd;\nfn dial(a): i64 { return a; }\n' > "$P/src/d.cyr"
printf 'mod\nee;\nfn dial(a): i64 { return a; }\n' > "$P/src/e.cyr"
printf 'mod xx; mod ff; fn dial(a): i64 { return a; }\n' > "$P/src/f.cyr"
for f in a b c d e f; do echo "include \"src/$f.cyr\""; done > "$P/tests/tcyr/t.tcyr"
printf 'var r = aa_dial(1) + bb_dial(1) + gg_zc(1) + cc_dial(1) + hh_zd(1) + dd_dial(1) + ee_dial(1) + ff_dial(1) - 8;\nsyscall(60, r);\n' >> "$P/tests/tcyr/t.tcyr"
cov --exec -v
if ran 8/8 && grep -q '^  Functions referenced: 8/8 (' "$W/out"; then ok "M3 a mod after another item, over two lines, two on a line: 8 of 8 referenced and executed"
else bad "M3 a mod after another item ($(grep -m1 'Functions referenced' "$W/out")) $(got)"; fi
dist
sed -i '1s|.*|include "dist/mods3.cyr"|; 2,6d' "$P/tests/tcyr/t.tcyr"
cov --exec -v
if grep -q '^# --- f.cyr ---$' "$P/dist/mods3.cyr" && ran 8/8; then ok "M3 ... and through the project's bundle"; else bad "M3 through the bundle $(got)"; fi

# ── M4: every fn of a line ────────────────────────────────────────────────────────────────────────
proj filed
printf 'object;\nfn z(a): i64 { return a; } fn two(a): i64 { return a; }\n' > "$P/src/a.cyr"
printf 'object; fn dial(a): i64 { return a; }\n' > "$P/src/b.cyr"
cov
if [ "$RC" = 0 ] && grep -q '^  Functions referenced: 0/3 (' "$W/out" && grep -q '^  a.cyr  .* 0/2 fns$' "$W/out" && grep -q '^  b.cyr  .* 0/1 fns$' "$W/out"; then ok "M4 the filed files: 2 fns and 1"
else bad "M4 the filed files ($(grep 'fns$\|referenced' "$W/out" | tr '\n' ';'))"; fi
proj line
printf '\n[lib]\nmodules = ["src/a.cyr", "src/b.cyr", "src/c.cyr"]\n' >> "$P/cyrius.cyml"
cat > "$P/src/a.cyr" <<'EOF'
fn one(a): i64 { return a; } fn no_one(a): i64 { return a; } fn long_one(a): i64 {
    return a;
} pub fn after(a): i64 { return a; } fn
  low(a): i64 { return a; }
EOF
printf 'mod net; fn dial(a): i64 { return a; } fn l(a): i64 { return a; } mod tel; fn dial(a): i64 { return a + 1; } fn no_l(a): i64 { return a; }\n' > "$P/src/b.cyr"
printf 'fn q_z1(a): i64 { return a; } fn z1(a): i64 { return a; } fn l_z1(a): i64 { return a; }\n' > "$P/src/c.cyr"
# c.cyr comes first here: the mods of b.cyr are not its own
printf 'include "src/c.cyr"\ninclude "src/a.cyr"\ninclude "src/b.cyr"\nvar r = long_one(1) + low(1) + tel_dial(1) + net_l(1) + q_z1(1) + z1(1) - 7;\nsyscall(60, r);\n' > "$P/tests/tcyr/t.tcyr"
want='src/a.cyr: after;src/a.cyr: no_one;src/a.cyr: one;src/b.cyr: net_dial;src/b.cyr: tel_no_l;src/c.cyr: l_z1;'
m4() { miss4=$(sed -n '/^-- Unexecuted (/,$p' "$W/out" | sed -n 's/^  \(src\/[^ ]* [a-z_0-9]*\).*/\1/p' | LC_ALL=C sort | tr '\n' ';'); ran 6/12 && [ "$miss4" = "$want" ]; }
cov --exec -v
if m4 && grep -q '^  Functions referenced: 6/12 (' "$W/out"; then ok "M4 every fn of a line: 6 of 12, each for its own declaration"
else bad "M4 every fn of a line $(got), want '$want'"; fi
dist
# in the bundle b.cyr's last mod stands above c.cyr's fns: they are tel_q_z1 and tel_z1 wherever it reaches
sed -i '1s|.*|include "dist/line.cyr"|; 2,3d' "$P/tests/tcyr/t.tcyr"
cov --exec -v
if [ "$RC" != 0 ]; then sed -i 's/ q_z1(/ tel_q_z1(/; s/ z1(/ tel_z1(/' "$P/tests/tcyr/t.tcyr"; cov --exec -v; fi
if grep -q '^# --- b.cyr ---$' "$P/dist/line.cyr" && m4; then ok "M4 ... through the project's bundle"; else bad "M4 ... through the project's bundle $(got), want '$want'"; fi

# ── M5: two arms that each close a brace ───────────────────────────────────────────────────────────
proj arms
printf '\n[lib]\nmodules = ["src/a.cyr", "src/b.cyr"]\n' >> "$P/cyrius.cyml"
printf '# the first module, with a conditional of its own\n#ifdef NO_SUCH\nvar av = 1;\n#endif\nfn af(a): i64 { return a; }\n' > "$P/src/a.cyr"
printf 'mod net;\nvar g = 0;\nfn dn(a): i64 {\n#ifdef NO_SUCH\n    return 1;\n}\n#else\n    return a;\n}\n#endif\nfn dial(a): i64 { return a; } g = 1; fn dial(a): i64 { return a + 1; }\n' > "$P/src/b.cyr"
printf 'include "src/a.cyr"\ninclude "src/b.cyr"\nvar r = af(1) + net_dn(1) + dial(1) - 4;\nsyscall(60, r);\n' > "$P/tests/tcyr/t.tcyr"
cov --exec -v
if ran 3/4 && miss 'src/b.cyr: net_dial' && ! miss 'src/b.cyr: dial'; then ok "M5 two arms that each close the body: dial ran, net_dial of the same line did not (3 of 4)"
else bad "M5 two arms that each close the body $(got)"; fi
dist
sed -i '1s|.*|include "dist/arms.cyr"|; 2d' "$P/tests/tcyr/t.tcyr"
cov --exec -v
if grep -q '^# --- b.cyr ---$' "$P/dist/arms.cyr" && ran 3/4 && miss 'src/b.cyr: net_dial' && ! miss 'src/b.cyr: dial'; then ok "M5 ... through the project's bundle"; else bad "M5 ... through the project's bundle $(got)"; fi

# ── D11: this repo's lib/ ─────────────────────────────────────────────────────────────────────────
proj repo
cp -R lib "$P/lib"
printf 'include "lib/alloc.cyr"\nvar p = alloc(16);\nstore64(p, 7);\nvar r = load64(p) - 7;\nsyscall(60, r);\n' > "$P/tests/tcyr/t.tcyr"
cov --full --exec -v
bad11=""
[ "$RC" = 0 ] || bad11="rc $RC;"
grep -q '^  alloc.cyr  .* [1-9][0-9]*/[0-9]* executed$' "$W/out" || bad11="$bad11 lib/alloc.cyr: nothing executed;"
for f in alloc_macos alloc_windows alloc_agnos alloc_cx; do
    grep -q "^  $f.cyr  .* fns, 0/[1-9][0-9]* executed\$" "$W/out" || bad11="$bad11 $(grep "^  $f.cyr " "$W/out");"
done
grep -qxF '  lib/alloc_macos.cyr: alloc  (a twin: another declaration of this name ran)' "$W/out" || bad11="$bad11 lib/alloc_macos.cyr: alloc is not listed as a twin;"
if [ -z "$bad11" ]; then ok "D11 a fn run only in lib/alloc.cyr leaves its macos, windows, agnos and cx twins unexecuted"
else bad "D11 this repo's alloc twins:$bad11"; fi

[ "$GATE_ROWS" -ge 43 ] || bad "only $GATE_ROWS rows ran"
[ "$GATE_FAILS" = 0 ] || { echo "FAIL: $G — $GATE_FAILS row(s)"; exit 1; }
echo "PASS: $G ($GATE_ROWS rows: executed coverage is counted by file and line; platform files and #ifdef arms no longer count for each other)"
