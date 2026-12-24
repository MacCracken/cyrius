#!/bin/sh
# tests/gates/toolchain/cybs_word_tables_typed.sh — 6.8.2
#
# A bare top-level `var x[N];` is N * 8 bytes under cycc and N BYTES under cybs, the bootstrap compiler the seed
# assembles. cybs compiles src/main.cyr to gen1, the first cycc of the seed chain, so a table src/ uses as N words
# (or as N * 8 bytes) had an eighth of its room in gen1, and a store past that went into the globals after it.
# gen1 crashed on an `#inline` replay nested three deep (`_inl_stk[3]` was one word) and on 512 bytes of PE import
# names, cut a file's name at 512 bytes in a diagnostic, and wrote a wrong JSX pragma past 32 bytes. build/cycc was
# right on all four. A TYPED array has the same room in both: `var x: i64[N];` is N words, and `var x: u8[N];` is N
# bytes under cycc and more under cybs. src/ types every table whose size needs it. CHANGELOG [6.8.2]
#
# Rows (A reads the source, B runs gen1):
#   A   every bare top-level array of src/, and of the lib/ files it includes, is on the list below with the bytes
#       it is used for, and its N is at least that many. A new one is red until it is typed or listed.
#   A2  the list holds no array that is gone.
#   A3  a top-level global there has a scalar type of 8 bytes or fewer, when it has one: cybs ignores the type and
#       gives a global 8 bytes, an array 8 bytes an element.
#   A4  no name is two things cybs mixes up. It looks a name up as an enum member, then a local, then a fn, then a
#       global. In gen1 a global with a fn's name was the fn's address (src/ had two: B5, B6), and a local or a
#       global with an enum member's name would be the member. cycc reads the global, or the local, in each case.
#   B1  `#inline` fns nested three deep: gen1 and $CYCC write the same program.
#   B2  a PE with 2,160 bytes of `#pe_import` names: the same.
#   B3  a 200-byte CYRIUS_JSX_PRAGMA: the same JavaScript.
#   B4  an error in an included file whose path is longer than 512 bytes: the same message.
#   B5  a struct literal baked into the image, in a program with a block: the same program (gen1 exited 132: the
#       table of block marks was a global with a fn's name, and the marks were stored over that fn's code).
#   B6  a dyn formed from a literal: the same (gen1 exited 139: a type name's length was read as a fn's address).
# An array in a top-level BLOCK (`if (..) { var x[N]; }`) is a global too, N * 8 bytes under cycc and N under cybs, so
# A reads every declaration outside a fn, wherever it stands on its line; an array inside a fn is N bytes in both.
#
# Mutants (programs/dev/mutate.cyr runs them). The first four also turn row A red: each array is bare and unlisted.
# mutant: replay_stack_bare src/frontend/parse/fn/inline.cyr - "var _inl_stk: i64[3];" => "var _inl_stk[3];" -> "B1: gen1"
# mutant: pe_names_bare src/backend/pe/emit.cyr - "var _pe_pending_imp_buf: u8[4096];" => "var _pe_pending_imp_buf[512];" -> "B2: gen1"
# mutant: jsx_pragma_bare src/backend/js/emit.cyr - "var _jsx_pragma: u8[256];" => "var _jsx_pragma[32];" -> "B3: gen1"
# mutant: file_name_bare src/frontend/lex/pp/include.cyr - "var _pp_curfile: u8[4096];" => "var _pp_curfile[512];" -> "B4: gen1"
# mutant: word_table_bare src/frontend/parse/stmt.cyr - "var _masg_ix: i64[3];" => "var _masg_ix[3];" -> "A: src/frontend/parse/stmt.cyr: _masg_ix[3]"
# mutant: listed_too_small src/frontend/lex/pp/derive.cyr - "var _pp_dl[136];" => "var _pp_dl[128];" -> "A: src/frontend/lex/pp/derive.cyr: _pp_dl[128]"
# mutant: wide_type src/frontend/parse/stmt.cyr - "var _masg_ix: i64[3];" => "var _masg_ix: u128[3];" -> "A3: src/frontend/parse/stmt.cyr: _masg_ix"
# mutant: block_table_bare src/main.cyr - "            var probe[1];" => "            var probe[1]; if (n > 0) { var probe_w[4]; }" -> "A: src/main.cyr: probe_w[4]"
# mutant: block_marks_named_as_fn src/common/util.cyr - "var _gvs_top = 0;" => "var _gvs_top = 0;\nvar _gvs_mark = 0;" -> "A4: _gvs_mark"
# mutant: local_named_as_member src/common/util.cyr _gvs_pop "var hi = GVCNT(S);" => "var hi = GVCNT(S); var SYS_GETPID = 0;" -> "A4: SYS_GETPID"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: cybs_word_tables_typed: cannot resolve ROOT"; exit 1; }
cd "$ROOT" || { echo "FAIL: cybs_word_tables_typed: cannot cd to $ROOT"; exit 1; }
[ -x bootstrap/asm ] || { echo "SKIP: cybs_word_tables_typed: bootstrap/asm missing"; exit 77; }
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: cybs_word_tables_typed: no compiler at $CC"; exit 1; }
# A mode the caller's shell carries would change what every compile below emits (as seed-derive-cycc.sh).
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON CYRIUS_TARGET_WIN CYRIUS_JSX_PRAGMA
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: cybs_word_tables_typed: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
fail=0
ok() { echo "  ok   $1"; }
bad() { echo "  FAIL: cybs_word_tables_typed $1"; fail=$((fail + 1)); }

# ── A: the source ─────────────────────────────────────────────────────────────────────────
# The bare arrays that hold bytes, or are already sized in bytes: name, the bytes used.
cat > "$D/list" <<'LIST'
_cyrius_lib 2048
_eb 3
_env_scratch 256
entry_off 4
_pe_imp_dll 256
_pe_pending_imp_dll 256
_pp_darr 2048
_pp_dl 136
_pp_dshadow 256
_pp_hostonly_name 128
_pp_incdir 481
_pp_mod_name 768
_pp_pkgver 65
_rf_ov 481
probe 1
ver_byte 1
ztail 8
LIST
# The files: src/, then the lib/ files they include, and those files' own, until no new one is found.
find src -name '*.cyr' | sort > "$D/files"
while :; do
  xargs awk '/^[ \t]*include "lib\// { split($0, p, "\""); print p[2] }' < "$D/files" | sort -u > "$D/inc"
  while read -r f; do [ ! -f "$f" ] || echo "$f"; done < "$D/inc" | cat - "$D/files" | sort -u > "$D/files2"
  cmp -s "$D/files" "$D/files2" && break
  mv "$D/files2" "$D/files"
done
nf=$(wc -l < "$D/files")
# One line per global that has an array or a type: `B <file> <name> <N>` bare, `T <file> <name> <type>` typed. One
# line per name with two meanings: `C <name>: <where>`. A fn starts at column 0 and ends at the next `}` there, or on
# its own line. Strings and comments are taken out first.
cat > "$D/walk.awk" <<'AWK'
function word(s) { sub(/^[ \t]+/, "", s); sub(/[^A-Za-z_0-9].*/, "", s); return s }
# The files lib/syscalls_<os>.cyr are alternatives: a name in two of them is one thing on each, so any other place wins.
function at(tab, nm) { if (nm ~ /^[A-Za-z_]/ && (!(nm in tab) || tab[nm] ~ /^lib\/syscalls_/)) tab[nm] = FILENAME ":" FNR }
function parts(t, sep, tab,    a, i, n) { n = split(t, a, sep); for (i = 1; i <= n; i++) at(tab, word(a[i])) }
function clash(ta, a, tb, b, reads,    nm) {
  for (nm in ta) if (nm in tb && !(ta[nm] ~ /^lib\/syscalls_/ && tb[nm] ~ /^lib\/syscalls_/))
    print "C " nm ": " a " at " ta[nm] " and " b " at " tb[nm] ": cybs reads " reads ". Rename one"
}
function vars(t,    nm, d, ar) {
  while (match(t, /(^|[^A-Za-z_0-9])var +[A-Za-z_]/)) {
    t = substr(t, RSTART + RLENGTH - 1); nm = word(t)
    if (infn) { at(loc, nm); continue }
    at(glob, nm)
    d = substr(t, length(nm) + 1); sub(/^ +/, "", d)
    if (d ~ /^\[/) { sub(/^\[ */, "", d); sub(/ *\].*/, "", d); print "B", FILENAME, nm, d }
    else if (d ~ /^:/) { sub(/^: */, "", d); ar = (d ~ /^[A-Za-z_0-9]+ *\[/) ? "array" : "scalar"; print "T", FILENAME, nm, word(d), ar }
  }
}
FNR == 1 { infn = 0; inen = 0 }
{ l = $0; gsub(/'([^'\\]|\\.)'/, "0", l); gsub(/"([^"\\]|\\.)*"/, "\"\"", l); sub(/#.*/, "", l) }
inen || l ~ /^[ \t]*((pub|public|private|secret) +)*enum / {
  s = l; if (!inen) { inen = 1; if (!sub(/^[^{]*\{/, "", s)) s = "" }
  if (sub(/\}.*/, "", s)) inen = 0
  parts(s, "[;,]", mem); next
}
l ~ /^((pub|public|private|secret) +)*fn / {
  s = l; sub(/^((pub|public|private|secret) +)*fn +/, "", s); at(fnat, word(s))
  if (match(s, /\([^)]*\)/)) parts(substr(s, RSTART + 1, RLENGTH - 2), ",", loc)
  infn = 1; vars(l); infn = (l !~ /\}[ \t]*$/); next
}
l ~ /^\}/ { infn = 0 }
{ vars(l) }
END {
  clash(glob, "a global", fnat, "a fn", "the global as the fn")
  clash(mem, "an enum member", loc, "a local", "the local as the member")
  clash(mem, "an enum member", glob, "a global", "the global as the member")
  for (n in fnat) nf++; for (n in glob) ng++; for (n in mem) nm++; for (n in loc) nl++
  print "N", nf + 0, ng + 0, nm + 0, nl + 0
}
AWK
xargs awk -f "$D/walk.awk" < "$D/files" > "$D/decls"
nb=$(grep -c '^B ' "$D/decls" || true); nt=$(grep -c '^T .* array$' "$D/decls" || true)
if [ "$nf" -lt 120 ] || [ $((nb + nt)) -lt 40 ]; then
  bad "A: only $nf files and $((nb + nt)) top-level arrays read (floors 120 and 40): the walk missed the source"
fi
awk 'NR == FNR { need[$1] = $2; next }
  $1 != "B" { next }
  !($3 in need) { print $2 ": " $3 "[" $4 "] is a bare top-level array: " $4 " bytes under cybs (rounded up to 8), " $4 " * 8 under cycc. Type it (`: i64[N]`, `: u8[N]`), or list its bytes here"; next }
  $4 !~ /^[0-9]+$/ || $4 + 0 < need[$3] { print $2 ": " $3 "[" $4 "] is used for " need[$3] " bytes and has " $4 " under cybs" }' "$D/list" "$D/decls" > "$D/a"
if [ -s "$D/a" ]; then while read -r l; do bad "A: $l"; done < "$D/a"
else ok "A: $nb bare top-level arrays in $nf files, each listed and long enough in bytes; $nt are typed"; fi
awk 'NR == FNR { if ($1 == "B") have[$3] = 1; next } !($1 in have) { print $1 }' "$D/decls" "$D/list" > "$D/a2"
if [ -s "$D/a2" ]; then while read -r l; do bad "A2: $l is on the list and is no bare top-level array now: drop its line"; done < "$D/a2"
else ok "A2: every array on the list is there"; fi
awk '$1 == "T" && $4 !~ /^(i8|i16|i32|i64|u8|u16|u32|u64|f32|f64|bool)$/ {
    print $2 ": " $3 " has the type " $4 ", no scalar of 8 bytes or fewer: cybs gives it 8 bytes" ($5 == "array" ? " an element" : "") }' "$D/decls" > "$D/a3"
if [ -s "$D/a3" ]; then while read -r l; do bad "A3: $l"; done < "$D/a3"
else ok "A3: every top-level type is a scalar of 8 bytes or fewer"; fi
read -r _ n1 n2 n3 n4 <<EOF
$(grep '^N ' "$D/decls")
EOF
if [ "$n1" -lt 6000 ] || [ "$n2" -lt 1800 ] || [ "$n3" -lt 500 ] || [ "$n4" -lt 2500 ]; then
  bad "A4: only $n1 fns, $n2 globals, $n3 enum members and $n4 locals read (floors 6000, 1800, 500, 2500)"
fi
sed -n 's/^C //p' "$D/decls" | sort > "$D/a4"
if [ -s "$D/a4" ]; then while read -r l; do bad "A4: $l"; done < "$D/a4"
else ok "A4: $n1 fns, $n2 globals, $n3 enum members and $n4 names of locals: none is two things to cybs"; fi

# ── B: gen1 ───────────────────────────────────────────────────────────────────────────────
bootstrap/asm < bootstrap/cybs.cyr > "$D/cybs" 2>/dev/null || true
chmod +x "$D/cybs"
[ -s "$D/cybs" ] || { echo "FAIL: cybs_word_tables_typed: the seed could not assemble bootstrap/cybs.cyr"; exit 1; }
"$D/cybs" < src/main.cyr > "$D/gen1" 2> "$D/gen1.err" || true
chmod +x "$D/gen1"
[ -s "$D/gen1" ] || { echo "FAIL: cybs_word_tables_typed: cybs produced no gen1 from src/main.cyr: $(head -1 "$D/gen1.err")"; exit 1; }

# both <row> <what> <want rc> <file> [flag]: gen1 and $CC compile $D/<file> with the exit code <want rc> and the
# same bytes on both streams. The environment is the caller's.
both() {
  r1=0; ( cd "$D" && ./gen1 ${5:-} < "$4" > g.out 2> g.err ) 2>/dev/null || r1=$?
  r2=0; ( cd "$D" && "$CC" ${5:-} < "$4" > c.out 2> c.err ) 2>/dev/null || r2=$?
  if [ "$r2" -ne "$3" ] || { [ "$3" -eq 0 ] && [ ! -s "$D/c.out" ]; }; then
    bad "$1: premise: $CC exits $r2 on $2, want $3: $(head -c 300 "$D/c.err")"
  elif [ "$r1" -ne "$r2" ]; then bad "$1: gen1 exits $r1 on $2, build/cycc $r2"
  elif ! cmp -s "$D/g.out" "$D/c.out"; then bad "$1: gen1 writes other bytes than build/cycc for $2"
  elif ! cmp -s "$D/g.err" "$D/c.err"; then bad "$1: gen1 says something else than build/cycc about $2"
  else ok "$1: gen1 and build/cycc agree on $2"; fi
}

# B1 — two plain fns stand first: the word a deep replay wrote over is a fn index, and index 0 does no harm.
cat > "$D/b1.cyr" <<'CYR'
fn z0(): i64 { return 0; }
fn z1(): i64 { return z0(); }
var G = 5;
#inline
fn n1(x): i64 { if (x > 3) { return x + G; } return x; }
#inline
fn n2(x): i64 { if (n1(x) > 4) { return n1(x) + 1; } return 2; }
#inline
fn n3(x): i64 { if (n2(x) > 5) { return n2(x) + 1; } return 3; }
fn main(): i64 {
    var s = 0;
    var i = 0;
    while (i < 4) { s = s + n3(i + 2); i = i + 1; }
    return s;
}
var r = main();
syscall(60, r);
CYR
both B1 "#inline fns nested three deep" 0 b1.cyr
rc=0; chmod +x "$D/c.out"; "$D/c.out" || rc=$?
[ "$rc" -eq 29 ] || bad "B1: the program build/cycc writes exits $rc, want 29"

# B2 — 60 names of 36 bytes with their NUL.
awk 'BEGIN { for (i = 0; i < 60; i++) { s = sprintf("Fn%03d", i); while (length(s) < 35) s = s "x"
    printf "#pe_import(\"user32.dll\", \"%s\")\n", s }
  print "syscall(60, 0);" }' > "$D/b2.cyr"
CYRIUS_TARGET_WIN=1; export CYRIUS_TARGET_WIN
both B2 "2,160 bytes of PE import names" 0 b2.cyr
unset CYRIUS_TARGET_WIN
grep -q 'Fn059xxxxxxxxxx' "$D/c.out" || bad "B2: premise: the PE build/cycc writes does not hold the last import's name"

# B3 — the pragma is every call's name in the output.
P=$(awk 'BEGIN { while (n++ < 200) printf "p" }')
echo 'export const A = () => <div>hi</div>;' > "$D/b3.tsx"
CYRIUS_JSX_PRAGMA=$P; export CYRIUS_JSX_PRAGMA
both B3 "a 200-byte CYRIUS_JSX_PRAGMA" 0 b3.tsx --emit-js
unset CYRIUS_JSX_PRAGMA
grep -q "$P(\"div\"" "$D/c.out" || bad "B3: premise: the JavaScript build/cycc writes does not call the pragma"

# B4 — the error is after a nested include: its line comes from the resume marker, which names the enclosing file.
S=$(awk 'BEGIN { while (n++ < 140) printf "d" }'); L=$S/$S/$S/$S/$S
mkdir -p "$D/$L" || { echo "FAIL: cybs_word_tables_typed: cannot make a long path under $D"; exit 1; }
echo 'fn inner(): i64 { return 5; }' > "$D/$L/in.cyr"
printf 'fn mid(): i64 { return inner(); }\ninclude "%s/in.cyr"\nfn after(): i64 { return nope1; }\n' "$L" > "$D/$L/mid.cyr"
printf 'include "%s/mid.cyr"\nsyscall(60, mid());\n' "$L" > "$D/b4.cyr"
both B4 "an error in a file whose path is $(printf '%s/mid.cyr' "$L" | wc -c) bytes" 1 b4.cyr
grep -q "d/mid\.cyr:3:.*nope1" "$D/c.err" || bad "B4: premise: build/cycc does not name the included file and its line 3"

# B5, B6 — each program needs a global of the compiler that had the name of one of its fns.
printf 'struct P { a; b; }\nfn f(x): i64 { if (x > 1) { return x; } return 0; }\nvar p = P { 3, 2 };\nsyscall(60, f(p.a));\n' > "$D/b5.cyr"
both B5 "a baked struct literal beside a block" 0 b5.cyr
cat > "$D/b6.cyr" <<'CYR'
trait Area { fn area(self): i64; }
impl Area for i64 { fn area(self): i64 { return self * self; } }
fn main(): i64 { var d: dyn Area = 5; return d.area(); }
syscall(60, main());
CYR
both B6 "a dyn formed from a literal" 0 b6.cyr

if [ "$fail" -ne 0 ]; then echo "FAIL cybs_word_tables_typed: $fail row(s) red"; exit 1; fi
echo "PASS cybs_word_tables_typed: the compiler's top-level tables have the room under cybs that they have under cycc, and gen1 does what build/cycc does on the six inputs that broke it"
exit 0
