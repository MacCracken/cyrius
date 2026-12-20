#!/bin/sh
# Gate: `mod NAME;` prefixes the functions of the file that says it and no other — not the file that includes it, not
# the files it includes (the user's D3, 2026-12-18, 6.7.22; the rule `private` follows).
#
# THE DEFECT (docs/development/issues/archived/2026-11-11-mod-scope-runs-past-the-included-file.md, ushma). The prefix
# was one cell that both top-level scans set and nothing put back, so an included library's `mod us;` ran on to the end
# of the program: the includer's `fn main` was `us_main` and the build "undefined function 'main'", its own `mod app;`
# was replaced, and a later file with no `mod` was prefixed too. `mod` could not namespace a library.
#
# ROWS (each program's exit status, or its refusal's line)
#   F  the filed repro's program: the library, `use us.helper;`, the includer's own `fn main`
#   S  the includer's fns above and below the include; its own `mod` in force again; two libraries' `mod`s; a later file
#      with none; a file the library includes; the library's fns on both sides of a nested include, and above its `mod`
#   D  what stands between two fns of one file does not end the prefix: a `#derive`, an impl, a struct, a var, an #ifdef,
#      and a second `mod` in the file replaces the first
#   C  a call parsed before the definition (pass 1's record) and a struct declared below its fn (the signature read again)
#   X  what the spill-over gave is gone: `us_mine` for the includer's `mine` is an undefined function
#   K  the same past 1,024 include spans
#   P  through `cyrius build`: a project with a version, whose first include is the library; a `[build] modules` file
# The same shapes on every target: tests/tcyr/crossos/mod_scope_is_its_file.tcyr.
#
# mutant: mod_runs_on_pass1 src/frontend/parse/fn/def.cyr _tl_scan1 "_mod_sync(S);" => "" -> "F the filed program"
# mutant: mod_runs_on_pass2 src/frontend/parse/fn/def.cyr _tl_scan2 "_mod_sync(S);" => "" -> "S two libraries"
# mutant: mod_kept_into_pass2 src/frontend/parse/fn/def.cyr _tl_pass2 "_mod_reset();" => "" -> "S a fn above its file's mod"
# mutant: mod_first_wins src/frontend/parse/fn/def.cyr _mod_set "if (i >= 0) { vec_set(_mod_tab, i + 1, noff); return 0; }" => "if (i >= 0) { return 0; }" -> "D a second mod in the file"
# mutant: entry_is_two_files src/frontend/lex/filemap.cyr _fm_file "if (load8(q + i) == 0) { return 0; }" => "if (load8(q + i) == 0) { return fid + expanded_line; }" -> "S the entry's own mod, below an include"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || { echo "FAIL: mod_scope_is_its_file: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: mod_scope_is_its_file: $CC missing"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mod_scope_is_its_file: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
. "$ROOT/tests/gates/gate.inc"

# runs <row> <want exit> <printf-fmt of the entry>
runs() {
    printf "$3" > "$T/m.cyr"
    rc=0; ( cd "$T" && "$CC" < m.cyr > m.bin 2> m.err ) || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/m.bin" ]; then bad "$1: does not compile (rc $rc): $(grep -m1 -E 'undefined|error' "$T/m.err")"; return; fi
    chmod +x "$T/m.bin"; got=0; "$T/m.bin" || got=$?
    if [ "$got" = "$2" ]; then ok "$1"; else bad "$1: exit $got, want $2"; fi
}
# undef <row> <name> <printf-fmt of the entry>: refused, naming the undefined function
undef() {
    printf "$3" > "$T/m.cyr"
    rc=0; ( cd "$T" && "$CC" < m.cyr > m.bin 2> m.err ) || rc=$?
    if [ "$rc" = 1 ] && grep -qF "undefined function '$2'" "$T/m.err"; then ok "$1"
    else bad "$1: rc $rc, want undefined function '$2': $(grep -m1 -E 'undefined|error' "$T/m.err")"; fi
}

printf 'mod us;\n\nfn helper(): i64 { return 7; }\n' > "$T/us.cyr"
printf 'mod them;\nfn helper(): i64 { return 5; }\n' > "$T/them.cyr"
printf 'fn inner(): i64 { return 9; }\n' > "$T/plain.cyr"
printf 'fn top(): i64 { return 4; }\nmod out;\nfn a(): i64 { return 1; }\ninclude "plain.cyr"\nfn b(): i64 { return 2; }\n' > "$T/outer.cyr"
printf 'include "us.cyr"\nfn mid(): i64 { return 3; }\n' > "$T/mid.cyr"

runs "F the filed program" 7 'include "us.cyr"\nuse us.helper;\nfn main(): i64 { return helper(); }\nvar r = main();\nsyscall(60, r);\n'

runs "S fns above and below the include" 6 'fn mine(): i64 { return 4; }\ninclude "us.cyr"\nfn mine2(): i64 { return 2; }\nsyscall(60, mine() + mine2());\n'
runs "S the entry's own mod, below an include" 3 'mod app;\nfn x(): i64 { return 1; }\ninclude "us.cyr"\nfn y(): i64 { return 2; }\nsyscall(60, app_x() + app_y());\n'
runs "S two libraries" 75 'include "us.cyr"\ninclude "them.cyr"\nsyscall(60, us_helper() * 10 + them_helper());\n'
runs "S a later file with no mod" 9 'include "us.cyr"\ninclude "plain.cyr"\nsyscall(60, inner());\n'
runs "S a file the library includes, and the library below it" 129 'include "outer.cyr"\nsyscall(60, out_a() * 100 + out_b() * 10 + inner());\n'
runs "S a fn above its file's mod" 4 'include "outer.cyr"\nsyscall(60, top());\n'
runs "S a file between the library and the entry" 37 'include "mid.cyr"\nsyscall(60, mid() * 10 + us_helper());\n'
runs "S a file the entry includes below its own mod" 9 'mod app;\ninclude "plain.cyr"\nsyscall(60, inner());\n'

runs "D a #derive between two fns" 3 'mod app;\nfn x(): i64 { return 1; }\n#derive(accessors)\nstruct P { a; b; }\nfn y(): i64 { return 2; }\nsyscall(60, app_x() + app_y());\n'
runs "D an impl, a struct, a var and an #ifdef between two fns" 18 'mod app;\nfn x(): i64 { return 1; }\nstruct P { a; }\nimpl P { fn g(self): i64 { return 6; } }\nvar v = 5;\n#ifdef NOPE\nmod no;\n#endif\nfn y(): i64 { var p = P { 1 }; return p.g() * 2; }\nsyscall(60, app_x() + app_y() + v);\n'
runs "D a second mod in the file" 12 'mod a;\nfn x(): i64 { return 1; }\nmod b;\ninclude "us.cyr"\nfn x(): i64 { return 2; }\nsyscall(60, a_x() * 10 + b_x());\n'
runs "D an impl below a library keeps its type's name" 6 'include "us.cyr"\nstruct P { a; }\nimpl P { fn g(self): i64 { return 6; } }\nfn z(): i64 { var p = P { 1 }; return p.g(); }\nsyscall(60, z());\n'

runs "C a call above the definition" 45 'fn go(): i64 { return later(4) * 10 + us_helper() - 2; }\ninclude "us.cyr"\nfn later(n): i64 { return n; }\nsyscall(60, go());\n'
runs "C a signature naming a struct declared below it" 21 'include "us.cyr"\nfn sum(p: R): i64 { return p.a + p.b + p.c; }\nstruct R { a; b; c; }\nfn go(): i64 { var r = R { 6, 7, 8 }; return sum(r); }\nsyscall(60, go());\n'

undef "X the includer's fn is not the library's" us_mine 'include "us.cyr"\nfn mine(): i64 { return 4; }\nsyscall(60, us_mine());\n'
undef "X a later file's fn is not the library's" us_inner 'include "us.cyr"\ninclude "plain.cyr"\nsyscall(60, us_inner());\n'

awk 'BEGIN { print "include \"plain.cyr\""; for (i = 0; i < 3000; i++) print "include \"plain.cyr\"" }' > "$T/spans.cyr"
runs "K past 1,024 include spans" 16 "$(cat "$T/spans.cyr")"'\ninclude "us.cyr"\nfn mine(): i64 { return inner(); }\nsyscall(60, mine() + us_helper());\n'

# ── P: through `cyrius build`, with a compiler store of this compiler's own ──────────────────────
"$CC" < cbt/cyrius.cyr > "$T/cyrius" 2> "$T/b.err" || bad "P cbt/cyrius.cyr does not build: $(grep -m1 error "$T/b.err")"
chmod +x "$T/cyrius"
mkdir -p "$T/home/bin" "$T/h" "$T/app/src"
ln -s "$CC" "$T/home/bin/cycc"
cp "$T/us.cyr" "$T/app/src/lib_us.cyr"
printf 'include "src/lib_us.cyr"\nuse us.helper;\nfn main(): i64 { return helper(); }\nvar r = main();\nsyscall(60, r);\n' > "$T/app/src/inc.cyr"
printf 'use us.helper;\nfn main(): i64 { return helper() + 1; }\nvar r = main();\nsyscall(60, r);\n' > "$T/app/src/mods.cyr"
# proj <row> <want exit> <entry> <manifest lines after [build]'s entry / output>
proj() {
    printf '[package]\nname = "app"\nversion = "0.0.1"\n\n[build]\nentry = "src/%s"\noutput = "build/app"\n%b' "$3" "$4" > "$T/app/cyrius.cyml"
    rm -rf "$T/app/build"; rc=0; got=none
    ( cd "$T/app" && env -u CYRIUS_DCE -u CYRIUS_DEFINES HOME="$T/h" CYRIUS_HOME="$T/home" CYRIUS_RESOLVED=1 "$T/cyrius" build ) > "$T/o.err" 2>&1 || rc=$?
    if [ -x "$T/app/build/app" ]; then got=0; "$T/app/build/app" || got=$?; fi
    if [ "$rc" = 0 ] && [ "$got" = "$2" ]; then ok "$1"; else bad "$1: rc $rc, exit $got, want $2: $(grep -m1 -E 'undefined|error' "$T/o.err")"; fi
}
proj "P a versioned project's first include" 7 inc.cyr ''
proj "P a [build] modules file" 8 mods.cyr 'modules = ["src/lib_us.cyr"]\n'

[ "$GATE_ROWS" -ge 20 ] || [ "$GATE_FAILS" -gt 0 ] || bad "only $GATE_ROWS rows ran, want 20"
if [ "$GATE_FAILS" = 0 ]; then echo "PASS: mod_scope_is_its_file — $GATE_ROWS rows: a mod prefixes its own file's functions and no other's"; exit 0; fi
echo "FAIL: mod_scope_is_its_file — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows failed"
exit 1
