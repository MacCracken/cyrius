#!/bin/sh
# target_peer_return_types_agree.sh — 6.7.19. Every fn lib/ defines more than once declares the
# same return type at every definition.
#
# ⛔ THE DEFECT. A fn defined more than once in lib/ is a target peer: lib/alloc{,_macos,_windows,
# _agnos,_cx}.cyr, lib/syscalls_{linux_common,x86_64_linux,aarch64_linux,macos,windows,
# x86_64_agnos}.cyr, the args / async / process / sync / thread peers, or two #ifdef arms of one
# file. One build sees exactly one of them, so a peer that declares no return type where its
# twin declares `: i64` changes what the SAME source does on that target only: an undeclared
# result is not i64-typed, so the overload dispatch that sends an i64 argument of println to
# println_int did not fire there. `println(alloc_used() - before)` (the last line of bote's
# ws_server filing) printed the number on Linux and read it as a string address on macOS and
# Windows — a page fault at 0 for a delta of 0 — and `println(sys_write(1, "ab\n", 3))` faulted at
# address 3 on Windows. Measured at 6.7.19: four alloc_* fns in the macOS and Windows heap peers
# and eleven sys_* wrappers in lib/syscalls_windows.cyr (read / write / open / close / lseek /
# exit / exit_group / chdir / fchownat / mmap / munmap). Nothing compared the peers' headers:
# each peer compiles alone, and a hosted test only sees the one that host builds.
#
# AXES
#   1  the reader reads: a fixture lib with each header spelling (typed, untyped, `pub` /
#      `public`, a header over three lines, a default with parentheses, a tuple and a `dyn`
#      return, a one-line body, an indented method that is NOT a top-level fn) yields each
#      return type right, and a fixture pair that disagrees is reported by name.
#   2  the census over $PEER_LIB (default lib/): every name defined more than once declares one
#      return type. Floors on the fns read (10,000) and on the names defined more than once
#      (200), so a reader that silently reads nothing FAILS instead of passing vacuously.
#   3  the dispatch the census protects: tests/tcyr/crossos/target_peers_return_i64.tcyr runs
#      each wrapper on real hosts (the cross-OS leg); this gate is the static half.
#
# MUTATION LEDGER (6.7.19, each in a scratch copy passed as PEER_LIB, gate re-run, discarded):
#   1. drop `: i64` from alloc_used in lib/alloc_macos.cyr -> FAIL axis 2 naming alloc_used and
#      both spellings (i64 / none) with their file:line
#   2. lib/syscalls_windows.cyr at its 6.7.19 base (eleven wrappers untyped) -> FAIL axis 2 on all
#      eleven names
#   3. the reader stops joining a header over several lines -> FAIL axis 1 (the three-line
#      header reads as untyped)
#   4. PEER_LIB = an empty directory -> FAIL on both floors
# CHANGELOG [6.7.19]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
NAME=target_peer_return_types_agree
LIB=${PEER_LIB:-"$ROOT/lib"}

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM

fails=0
ok()  { printf '  ok: %s\n' "$1"; }
bad() { printf '  FAIL: %s\n' "$1"; fails=$((fails + 1)); }

# The reader: one "name<TAB>return type<TAB>file:line" row per top-level fn header (a line that
# starts `fn`, `pub fn` or `public fn`; an indented fn is a method and not a peer). A header whose
# parameter list runs past its line is joined with the following lines until its parentheses
# balance. The return type is the text between the closing parenthesis and `{` / `;` / a comment,
# after the `:`, spaces collapsed; no `:` is "(none)".
cat > "$T/reader.awk" <<'EOF'
function depth_of(s,   i, n, c, d) {
    d = 0; n = length(s)
    for (i = 1; i <= n; i++) { c = substr(s, i, 1); if (c == "(") d++; else if (c == ")") d-- }
    return d
}
function emit(hdr, where,   name, rest, d, i, n, c, tail, rt) {
    name = hdr; sub(/^((pub|public)[ \t]+)?fn[ \t]+/, "", name); sub(/[ \t]*\(.*/, "", name)
    rest = hdr; sub(/^[^(]*\(/, "", rest)
    d = 1; i = 1; n = length(rest)
    while (i <= n && d > 0) { c = substr(rest, i, 1); if (c == "(") d++; else if (c == ")") d--; i++ }
    tail = substr(rest, i)
    sub(/[{;#].*/, "", tail)
    rt = "(none)"
    if (tail ~ /^[ \t]*:/) {
        rt = tail; sub(/^[ \t]*:[ \t]*/, "", rt); sub(/[ \t]+$/, "", rt); gsub(/[ \t]+/, " ", rt)
        if (rt == "") rt = "(none)"
    }
    printf "%s\t%s\t%s\n", name, rt, where
}
FNR == 1 { pend = "" }
pend != "" {
    pend = pend " " $0; lines++
    if (depth_of(pend) <= 0 || lines > 40) { emit(pend, where); pend = "" }
    next
}
/^((pub|public)[ \t]+)?fn[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*\(/ {
    where = FILENAME ":" FNR
    if (depth_of($0) > 0) { pend = $0; lines = 1; next }
    emit($0, where)
}
EOF

# disagree FILE...: one line per name whose definitions declare more than one return type.
disagree() {
    awk -f "$T/reader.awk" "$@" > "$T/rows" || return 2
    awk -F'\t' '
        { k = $1; n[k]++; s[k] = s[k] "  " $3 " (" $2 ")"; if (!(k SUBSEP $2 in seen)) { seen[k, $2] = 1; t[k]++ } }
        END { for (k in n) if (t[k] > 1) print k ":" s[k] }' "$T/rows" | sort > "$T/disagree"
}

# ── axis 1: the reader reads every header spelling ──────────────────────────────────────────
echo "axis 1 — the reader reads each fn header spelling:"
mkdir -p "$T/fx"
cat > "$T/fx/a.cyr" <<'EOF'
fn fx_typed(a, b): i64 {
fn fx_untyped(a) {
pub fn fx_pub(a): bool { return 1; }
public fn fx_public(): Str {
fn fx_multi(a,
            b,
            c): i64 {
fn fx_default(a, b = (1 + 2)): i64 { return a; }
fn fx_tuple(a): (f64, f64) {
fn fx_dyn(a): dyn Shape {
fn fx_comment(a) { # : i64 in a comment is not a return type
fn fx_pair(a): i64 { return 0; }
impl Foo {
    fn fx_method(self): i64 { return 0; }
}
EOF
cat > "$T/fx/b.cyr" <<'EOF'
fn fx_pair(a) { return 0; }
fn fx_typed(x, y): i64 { return 1; }
EOF
awk -f "$T/reader.awk" "$T/fx/a.cyr" > "$T/fx.rows" 2> "$T/fx.err" || bad "the reader failed on the fixture: $(cat "$T/fx.err")"
want="fx_typed	i64
fx_untyped	(none)
fx_pub	bool
fx_public	Str
fx_multi	i64
fx_default	i64
fx_tuple	(f64, f64)
fx_dyn	dyn Shape
fx_comment	(none)
fx_pair	i64"
got=$(cut -f1,2 "$T/fx.rows")
if [ "$got" = "$want" ]; then
    ok "10 fixture headers read right (typed, untyped, pub, public, three lines, a default with parentheses, tuple, dyn, a comment, one line); the indented method skipped"
else
    bad "the fixture headers read wrong — want:"
    printf '%s\n' "$want" | sed 's/^/        /'
    echo "      got:"
    printf '%s\n' "$got" | sed 's/^/        /'
fi
disagree "$T/fx/a.cyr" "$T/fx/b.cyr"
got=$(cut -d: -f1 "$T/disagree")
if [ "$got" = "fx_pair" ]; then
    ok "a fixture pair that disagrees (fx_pair: i64 / none) is reported, a pair that agrees (fx_typed) is not"
else
    bad "the fixture disagreement read as [$(tr '\n' ' ' < "$T/disagree")], want [fx_pair]"
fi

# ── axis 2: the census over lib/ ────────────────────────────────────────────────────────────
echo "axis 2 — every fn defined more than once in ${LIB#"$ROOT"/} declares one return type:"
set -- "$LIB"/*.cyr
if [ -f "$1" ]; then disagree "$@"; else : > "$T/rows"; : > "$T/disagree"; fi
nfn=$(awk 'END { print NR }' "$T/rows")
nmulti=$(cut -f1 "$T/rows" | sort | uniq -d | awk 'END { print NR }')
if [ "$nfn" -ge 10000 ]; then ok "$nfn fn headers read (floor 10000)"
else bad "only $nfn fn headers read (floor 10000) — the reader or the path is broken"; fi
if [ "$nmulti" -ge 200 ]; then ok "$nmulti names defined more than once (floor 200)"
else bad "only $nmulti names defined more than once (floor 200) — the peers were not read"; fi
nd=$(awk 'END { print NR }' "$T/disagree")
if [ "$nd" = 0 ]; then
    ok "every one of the $nmulti declares the same return type at each definition"
else
    bad "$nd name(s) declare a different return type in different peers (an untyped result changes overload dispatch on that target only):"
    sed 's/^/        /' "$T/disagree"
fi

echo ""
if [ "$fails" = 0 ]; then
    echo "PASS: $NAME — every fn lib/ defines more than once declares one return type ($nmulti names, $nfn headers)"
    exit 0
fi
echo "FAIL: $NAME — $fails check(s) failed"
exit 1
