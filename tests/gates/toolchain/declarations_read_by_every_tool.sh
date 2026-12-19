#!/bin/sh
# tests/gates/toolchain/declarations_read_by_every_tool.sh — 6.7.22 (D-a14, the user 2026-12-18)
#
# EVERY REFERENCE TOOL READS EVERY DECLARATION OF A FILE, WHEREVER IT STANDS ON ITS LINE.
#
# WHY. The compiler reads tokens. `cyrius header`, `cyrius coverage`, `cyrius api-surface`, cyrdoc, the
# type audit and the LSP each asked a LINE for the one declaration it opens with, so the second fn of
# `fn z(a) { .. } fn two(a) { .. }`, the fn after `object;` and the one after the `}` of a longer body
# had no C prototype, were in no coverage total, in no API snapshot and in no documentation, rc 0. They
# loop over one walk now (cbt/srcscan.cyr `_src_next`).
#
# ⭐ THE ORACLE IS THE COMPILER: each shape is compiled as an `object;` and the fns the tools name are the
# fns its symbol table holds (nm; off x86_64 Linux, or with no nm, the rows keep the written list alone,
# and the gate says so and exits 77).
#
# ROWS
#   W1  the two filed files, verbatim
#   W2  a fn after each other item of its line: a var, a const, an enum, a struct, a union, an impl, a
#       trait, a `use`, an `#assert`, a longer fn's `}`, three fns, a file that is one line
#   W3  a declaration whose words stand on lines of their own: `pub`, `fn`, the name, the `(`, an
#       attribute, comments between
#   W4  what declares nothing: a fn in a string, in a comment, in a `#define`'s body; a method and a
#       trait's fn are no fn of the file
#   W5  a fn in a top-level block, and the ones below two `#ifdef` arms that each open a brace and share
#       the `}`, which hid the rest of the file
#   W6  `private` anywhere an item may start makes the file private: only its `pub` fns are surface
#   W7  the LSP's other kinds: each var, struct, enum and member of a line; a `for`'s var is none
#   W8  cyrdoc: the doc above the line is each of its fns', a body's comment is not the next fn's, a
#       wrapped signature is printed whole; `--check` counts them
#   W9  the type audit counts a public fn whose parameter list wraps
#   W10 `cyrius header` sizes the second struct of a line
#   W11 (D-a13, the user 2026-12-18) each tool names a fn below `mod NAME;` as a caller writes it and as
#       the object holds it: the filed file, a mod on the fn's line, the next mod, a `_` in the mod's name,
#       a generic, `main`, a method (no mod in its name), and what a `#derive` below a mod generates.
#       api-surface, cyrdoc and the audit said `dial`, so two mods' `dial` were one name twice
#   W12 the arms of a conditional are one or the other: each starts where its conditional did. Read as one
#       text, the two braces of W5's pair left what follows a brace deep: a `mod` there was not seen, a
#       struct had no size, a statement did not end the `mod`, a `#derive` generated nothing. The same for
#       arms inside a body, arms that close a brace, a value or a body with an arm for each target, a
#       `mod` one arm ends, a `pub` above the conditional, `#elif`, one conditional in another, and two
#       conditionals with no `#else` that share the `}`. What is in an uncompiled arm is listed (f0)
#   W13 below two conditionals no rule pairs (a var between them), a `mod`, a struct, a union, an enum or
#       an impl still reads as the top-level declaration it can only be
#
# MUTATION (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/declarations_read_by_every_tool.sh`):
# mutant: opens_line cbt/srcscan.cyr _src_fn_item "if (at < 0) {" => "if (at < 0 || _src_opens_line(w.buf, s) == 0) {" -> "W2 after a var, cyrius header"
# mutant: depth_0 cbt/srcscan.cyr _src_fn_item "if (at < 0) {" => "if (at < 0 || w.depth > 0) {" -> "W5 a top-level block, cyrius api-surface"
# mutant: no_method cbt/srcscan.cyr _src_fn_item "    if (w.blk > 0) { return _src_found(w, SRC_DECL_METHOD, s, at); }" => "" -> "W4 an impl's methods, cyrius coverage"
# mutant: blk_stays cbt/srcscan.cyr _src_punct "        if (w.depth < w.blk) { w.blk = 0; }" => "" -> "W4 an impl's methods, the LSP"
# mutant: define cbt/srcscan.cyr _src_hash "if (al == 0) { return _src_go(w, _src_line_end(b, w.p, w.len)); }" => "if (al == 0) { w.p = w.p + 1; return 0; }" -> "W4 a string, a comment, a #define, cyrius header"
# mutant: same_line cbt/srcscan.cyr _src_name_from "_src_skip_ws_nl(buf, p, lim)" => "_src_skip_ws(buf, p, lim)" -> "W3 pub, fn and the name apart, cyrdoc"
# mutant: private_opens cbt/srcscan.cyr _src_file_private "if (e - p == 7 && " => "if (_src_opens_line(buf, p) == 1 && e - p == 7 && " -> "W6 object; private;, cyrius api-surface"
# mutant: no_pub cbt/srcscan.cyr _src_word "        if (k == SRC_W_PUB) { w.vis = 1; }" => "" -> "W6 private below the fns, cyrius header"
# mutant: for_var cbt/srcscan.cyr _src_item "    if (k == SRC_W_VAR && w.start == 0 && _src_opens_line(b, s) == 0) { k = SRC_W_NONE; }" => "" -> "W7 vars"
# mutant: one_value cbt/srcscan.cyr _src_item "if (w.vr == 2 && " => "if (w.vr == 3 && " -> "W7 vars"
# mutant: one_member cbt/srcscan.cyr _src_punct "    if (c == 59) {\n        if (w.par == 0) { w.want = 1; }" => "    if (c == 59) {" -> "W7 enums and members"
# mutant: body_doc programs/cyrdoc.cyr process_file "        if (pi < ff && w.nest == 1) { pi = 0 - 1; }" => "" -> "W8 a body's own comment documents no fn"
# mutant: own_lines programs/cyrdoc.cyr process_file "if (pi < ff || is_comment_line(buf + qs, qn) == 1) { break; }" => "break;" -> "W8 a doc above a pub on its own line"
# mutant: sig_line programs/cyrdoc.cyr _doc_sig_end "        if (c == 123) { return p; }" => "        if (c == 123 || c == 10) { return p; }" -> "W8 a wrapped signature"
# mutant: audit_line programs/cyrius_type_audit.cyr _ta_annotated "_src_skip_ws_nl(buf, _src_skip_parens(buf, p, len), len)" => "_src_skip_ws(buf, _src_skip_parens(buf, p, len), len)" -> "W9 a list that wraps"
# mutant: struct_opens cbt/quality.cyr _hdr_scan_decls "if (w.kind == SRC_DECL_STRUCT) {" => "if (w.kind == SRC_DECL_STRUCT && _src_opens_line(b, w.from) == 1) {" -> "W10 the structs of one line"
# mutant: api_bare programs/cyrius_api_surface.cyr _scan_fns "var sym = _src_sym(w);" => "var sym = str_new(filebuf + w.at, w.n);" -> "W11 the filed file's snapshot"
# mutant: derive_bare programs/cyrius_api_surface.cyr _push_synthesized "_src_mod_name(_asf_walk, struct_at, struct_off, struct_len)" => "str_new(struct_off, struct_len)" -> "W11 what a #derive generates"
# mutant: doc_bare programs/cyrdoc.cyr process_file "var sym = _src_sym(w);" => "var sym = str_new(buf + w.at, w.n);" -> "W11 the filed file, cyrdoc"
# mutant: audit_bare programs/cyrius_type_audit.cyr _audit_file "var sym = _src_sym(w);" => "var sym = str_new(buf + w.at, w.n);" -> "W11 two mods on the fns' lines, cyrius type-audit"
# mutant: arm_depth cbt/srcscan.cyr _src_arm "    w.depth = s.depth;" => "" -> "W12 a statement below the pair, cyrius header"
# mutant: arm_start cbt/srcscan.cyr _src_arm "    w.start = s.start;" => "" -> "W12 a value and a body with an arm for each, cyrdoc"
# mutant: arm_vis cbt/srcscan.cyr _src_arm "    w.vis = s.vis;" => "" -> "W12 a pub above the pair, cyrius api-surface"
# mutant: arm_blk cbt/srcscan.cyr _src_arm "    w.blk = s.blk;" => "" -> "W12 an impl closed in each arm, the LSP"
# mutant: arm_mod cbt/srcscan.cyr _src_arm "    if (m == _src_mod_ent(w, w.p)) { return 0; }" => "    return 0;" -> "W12 a mod one arm ends, cyrius coverage"
# mutant: arm_nested cbt/srcscan.cyr _src_cond_note "c.alt = 1; return c.dep;" => "c.alt = 1; return dep;" -> "W12 a pair in one of two conditionals, cyrius header"
# mutant: no_pair cbt/srcscan.cyr _src_cond_note "    if (o == 0 || c.net == 0 || c.alt == 1) { return dep; }" => "    return dep;" -> "W12 two conditionals with no #else, cyrius api-surface"
# mutant: no_elif cbt/srcscan.cyr _src_cond_kind "k = SRC_COND_ELSE; }" => "k = SRC_COND_IF; }" -> "W12 a statement below an #elif, cyrius header"
# mutant: derive_deep programs/cyrius_api_surface.cyr _scan_file "if (st == 0) {\n            # A `#derive" => "if (st == 0 && pos == 0) {\n            # A `#derive" -> "W12 what a #derive generates below the pair"
# mutant: no_top cbt/srcscan.cyr _src_word "    if (k == SRC_W_IMPL || k == SRC_W_MOD || k == SRC_W_STRUCT || k == SRC_W_UNION || k == SRC_W_ENUM) { _src_top(w); }" => "" -> "W13 a mod below them, cyrius header"
# mutant: top_struct cbt/srcscan.cyr _src_word " || k == SRC_W_STRUCT" => "" -> "W13 a struct below them is sized"
# mutant: top_union cbt/srcscan.cyr _src_word " || k == SRC_W_UNION" => "" -> "W13 a union below them is sized"
# mutant: top_enum cbt/srcscan.cyr _src_word " || k == SRC_W_ENUM" => "" -> "W13 an enum and its members below them"
# mutant: top_impl cbt/srcscan.cyr _src_word "k == SRC_W_IMPL || k == SRC_W_MOD" => "k == SRC_W_MOD" -> "W13 a var below an impl below them"
# mutant: mod_stays cbt/srcscan.cyr _src_mod_ent "if (load64(m) < p) {" => "if (i == 0) {" -> "W11 the filed file, cyrdoc"
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
G=declarations_read_by_every_tool
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
. "$ROOT/tests/gates/gate.inc"
export LC_ALL=C

# built here, from the tree under test
tool() {
    "$CC" < "$1" > "$W/$2" 2> "$W/build.err" && [ -s "$W/$2" ] \
        || { echo "FAIL: $G: $1 does not build: $(grep -m1 '^error' "$W/build.err")"; exit 1; }
    chmod +x "$W/$2"
}
tool cbt/cyrius.cyr cyrius
tool programs/cyrdoc.cyr cyrdoc
tool programs/cyrius_api_surface.cyr api
tool programs/cyrius_type_audit.cyr audit
tool programs/cyrius-lsp.cyr lsp

P="$W/proj"
mkdir -p "$P/src" "$P/tests/tcyr" "$P/docs" "$W/home/bin" "$W/tmp"
cp "$CC" "$W/home/bin/cycc"
ln -s "$ROOT/lib" "$P/lib"
printf '[package]\nname = "proj"\nversion = "0.1.0"\n' > "$P/cyrius.cyml"
printf 'syscall(60, 0);\n' > "$P/tests/tcyr/t.tcyr"
F="$P/src/m.cyr"
nm_ok=0
case "$(uname -s)-$(uname -m)" in Linux-x86_64) if command -v nm > /dev/null 2>&1; then nm_ok=1; fi ;; esac

words() { sort | tr '\n' ' ' | sed 's/ $//'; }
in_proj() { ( cd "$P" && env -u CYRIUS_DEFINES -u CYRIUS_COVERAGE TMPDIR="$W/tmp" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 timeout 60 "$@" ); }
# the names each tool gives the fns of src/m.cyr
by_object() { ( cd "$P" && "$CC" < src/m.cyr > "$W/m.o" 2> "$W/m.err" ) || { echo "NO BUILD: $(grep -m1 '^error' "$W/m.err")"; return 0; }
    nm "$W/m.o" | sed -n 's/^[0-9a-f]* [Tt] //p' | grep -v '^_cyrius_init$' | words; }
by_header() { in_proj "$W/cyrius" header src/m.cyr 2> /dev/null | sed -n 's/^cyr_val[0-9]* \([A-Za-z0-9_]*\)(.*/\1/p' | words; }
by_coverage() { in_proj "$W/cyrius" coverage -v 2> /dev/null | sed -n '/^-- Unreferenced (/,/^$/s/^  src\/m\.cyr: //p' | words; }
by_api() { rm -f "$P/docs/api-surface.snapshot"; in_proj "$W/api" --update --scope project > /dev/null 2>&1
    sed -n 's/^m::\(.*\)\/.*/\1/p' "$P/docs/api-surface.snapshot" 2> /dev/null | words; }
by_cyrdoc() { in_proj "$W/cyrdoc" src/m.cyr 2> /dev/null | sed -n 's/^### `fn \([A-Za-z0-9_]*\).*/\1/p' | words; }
by_audit() { in_proj "$W/audit" --module=m 2> /dev/null | sed -n 's/^  m:://p' | words; }
frame() { printf 'Content-Length: %d\r\n\r\n%s' "$(printf '%s' "$1" | wc -c | tr -d ' ')" "$1"; }
# by_lsp <SymbolKind numbers, a sed alternation>
by_lsp() {
    u="file://$F"
    { frame '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"capabilities":{}}}'
      frame '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"'"$u"'","languageId":"cyrius","version":1,"text":""}}}'
      frame '{"jsonrpc":"2.0","id":2,"method":"textDocument/documentSymbol","params":{"textDocument":{"uri":"'"$u"'"}}}'
      frame '{"jsonrpc":"2.0","id":99,"method":"shutdown"}'; } > "$W/lsp.in"
    ( cd "$W" && PATH=/usr/bin:/bin HOME="$W/nohome" TMPDIR="$W/tmp" timeout 30 "$W/lsp" < "$W/lsp.in" > "$W/lsp.out" 2> /dev/null ) || :
    tr '{' '\n' < "$W/lsp.out" | sed -n -E 's/^"name":"([A-Za-z0-9_]*)","kind":('"$1"'),.*/\1/p' | words
}

# say <row> <want> <got>
say() { if [ "$2" = "$3" ]; then ok "$1: ${2:-none}"; else bad "$1: want '$2', got '$3'"; fi; }
# every <row> <the fns, sorted> <source (printf)> [<cyrdoc's> [<the object's> [<the audit's: the ones with
# no return type>]]] (each the fns when empty)
every() {
    printf "$3" > "$F"
    if [ "$nm_ok" = 1 ]; then say "$1, the object's own symbols" "${5:-$2}" "$(by_object)"; fi
    say "$1, cyrius header" "$2" "$(by_header)"
    say "$1, cyrius coverage" "$2" "$(by_coverage)"
    say "$1, cyrius api-surface" "$2" "$(by_api)"
    say "$1, cyrdoc" "${4:-$2}" "$(by_cyrdoc)"
    say "$1, cyrius type-audit" "${6:-${4:-$2}}" "$(by_audit)"
    say "$1, the LSP" "$2" "$(by_lsp 12)"
}
B='(a) { return a; }'

# ── W1: the filed files. Their fns are annotated, so the audit, which lists the ones that are not, names none
printf 'object;\nfn z(a): i64 { return a; } fn two(a): i64 { return a; }\n' > "$F"
say "W1 a.cyr, cyrius header" "two z" "$(by_header)"
say "W1 a.cyr, cyrius coverage" "two z" "$(by_coverage)"
say "W1 a.cyr, cyrius api-surface" "m::two/1 m::z/1" "$(by_api > /dev/null; words < "$P/docs/api-surface.snapshot")"
printf 'object; fn dial(a): i64 { return a; }\n' > "$F"
say "W1 b.cyr, cyrius header" "dial" "$(by_header)"
say "W1 b.cyr, cyrius coverage" "dial" "$(by_coverage)"
say "W1 b.cyr, cyrius api-surface" "m::dial/1" "$(by_api > /dev/null; words < "$P/docs/api-surface.snapshot")"

# ── W2: after another item
every "W2 after a var" "f1" "object;\nvar x = 1; fn f1$B\n"
every "W2 after a var of two values" "dm f1" "object;\nfn dm(a): (i64, i64) { return (a, a); }\nvar q, r = dm(3); fn f1$B\n" "" "" "f1"
every "W2 after a const" "f1" "object;\nconst C = 3; fn f1$B\n"
every "W2 after an enum, a struct, a union" "f1 f2 f3" "object;\nenum E { A; B = 4; } fn f1$B struct S { x; } fn f2$B union U { x; y; } fn f3$B\n"
every "W2 after the brace of a longer body" "f1 f2" "object;\nfn f1(a) {\n    if (a == 1) { return 2; }\n    return a;\n} pub fn f2$B\n"
every "W2 three fns, one const, one inline" "f1 f2 f3" "object; fn f1$B const fn f2$B #inline fn f3$B\n"
every "W2 after an attribute with an argument" "f1 f2" "object; #deprecated(\"fn no(a)\") fn f1$B #must_use pub fn f2$B\n"
every "W2 after an assert" "f1" "object;\n#assert 1 == 1; fn f1$B\n"
every "W2 a file that is one line, no line end" "f1 f2" "object; fn f1$B fn f2$B"

# ── W3: over several lines
every "W3 pub, fn and the name apart" "f1 f2 f3" "object;\npub\nfn f1$B\nfn\n  f2$B\nfn # why\n  # more\n  f3\n  $B\n"
every "W3 an attribute above a pub above the fn" "f1 f2" "object;\n#inline\npub\nfn f1$B public\n  fn f2$B\n"
every "W3 a parameter list that wraps, a brace in a default" "f1 f2" "object;\nfn f1(a,\n  b = \"}{\",\n  c = 1) { return a; } fn f2$B\n"

# ── W4: what declares nothing. cyrdoc and the audit list methods, as they did
every "W4 a string, a comment, a #define" "f1 f2" "object;\n#define MK fn mk$B\nfn f1$B var s = \"; fn s1(a) {\"; # fn c1(a) {\nvar t = \"\nfn t1(a) {\n\"; fn f2$B\n"
every "W4 an impl's methods" "f1" "object;\nstruct Sx { a; } impl Sx { fn m1(self) { return 1; } fn m2(self) { return 2; } } fn f1$B\n" "f1 m1 m2" "Sx_m1 Sx_m2 f1"
every "W4 a trait's fns" "f1" "object;\ntrait Tr { fn t1(self): i64; } fn f1$B\n" "f1 t1" "f1" "f1"

# ── W5: not at brace depth 0
every "W5 a top-level block" "f1 f2" "object;\nif (1 == 1) { fn f1$B }\nfn f2$B\n"
# (a file's two arms are both read, whichever the target compiles)
every "W5 two arms that share a brace" "f0 f1 f2 f3" "object;\n#ifdef NO_SUCH\nfn f0(a) {\n#else\nfn f1(a) {\n#endif\n    return a;\n}\nfn f2$B fn f3$B\n" "" "f1 f2 f3"

# ── W6: `private` (a file-private fn is in the object too, so nm is no oracle here)
priv() { printf "$2" > "$F"
    say "$1, cyrius header" "f2" "$(by_header)"; say "$1, cyrius coverage" "f2" "$(by_coverage)"; say "$1, cyrius api-surface" "f2" "$(by_api)"; }
priv "W6 object; private;" "object; private; fn f1$B pub fn f2$B\n"
priv "W6 private after a var" "object;\nvar x = 1; private\nfn f1$B pub fn f2$B\n"
priv "W6 private below the fns" "object;\nfn f1$B pub fn f2$B\nprivate # why\n"

# ── W7: the LSP's other kinds
printf 'fn dm(a): (i64, i64) { return (a, a); }\nvar a1 = 1; var b1 = 2; var c1, d1 = dm(3); struct S1 { x; } struct S2 { y; }\nenum E1 { M1; M2 = 3; } enum E2 { M3; M4 = 7, M5 }\nvar g1 = 3; var g2 = g1 + 1;\nfor (var no = 0; no < 3; no = no + 1) { var no2 = 1; }\n' > "$F"
if ( cd "$P" && "$CC" < src/m.cyr > "$W/m.bin" 2> "$W/m.err" ); then ok "W7 premise: the file compiles"; else bad "W7 premise: $(grep -m1 '^error' "$W/m.err")"; fi
say "W7 vars" "a1 b1 c1 d1 g1 g2" "$(by_lsp 13)"
say "W7 structs" "S1 S2" "$(by_lsp 23)"
say "W7 enums and members" "E1 E2 M1 M2 M3 M4 M5" "$(by_lsp '10|22')"

# ── W8: cyrdoc's page
doc() { printf "$1" > "$F"; in_proj "$W/cyrdoc" src/m.cyr 2>&1 | sed '1,2d' | grep -v '^$' | tr '\n' '|'; }
chk() { rc=0; o=$(in_proj "$W/cyrdoc" --check src/m.cyr 2>&1) || rc=$?; echo "$rc|$(echo "$o" | tr '\n' '|')"; }
say "W8 the block above a line is each of its fns'" '### `fn f1(a)`|Both.|### `fn f2(a)`|Both.|' "$(doc "# Both.\nfn f1$B fn f2$B\n")"
say "W8 ... --check" "0|2 documented, 0 undocumented (2 total)|" "$(chk)"
say "W8 a body's own comment documents no fn" '### `fn f1(a)`|One.|### `fn f2(a)`|' "$(doc "# One.\nfn f1(a) {\n    return a;\n    # the end\n} fn f2$B\n")"
say "W8 ... --check" "1|  undocumented: f2|1 documented, 1 undocumented (2 total)|" "$(chk)"
say "W8 a doc above a pub on its own line, and one between an attribute and its fn" '### `fn f1(a)`|One.|### `fn f2(a)`|Two.|' "$(doc "# One.\npub\nfn f1$B\n#inline\n# Two.\nfn f2$B\n")"
say "W8 a wrapped signature, its comments left out" '### `fn f1(a, b = "} # {", c: i64): i64`|' "$(doc "fn f1(a, # one\n      b = \"} # {\",\n      c: i64\n  ): i64\n{ return a; }\n")"
say "W8 an fn in a multi-line string is not documented" '### `fn f1(a)`|' "$(doc "var s = \"\nfn no(a) {\n\"; fn f1$B\n")"

# ── W9, W10
printf 'fn f1(a,\n      b) { return a; }\nfn f2<T>(a: T,\n      b = (1)\n  )\n  : i64 { return 1; }\n' > "$F"
say "W9 a list that wraps is audited" "f1|2|1" "$(by_audit)|$(in_proj "$W/audit" --module=m --summary 2>&1 | sed -n 's/^  total public fns: *//p')|$(in_proj "$W/audit" --module=m --summary 2>&1 | sed -n 's/^  with return annotation: *//p')"
printf 'struct A1 { a; } struct B1 { a; b; } enum En { X; } struct C1 { a; b; c; }\nfn f1(): B1 { var r: B1 = B1 { a: 1, b: 2 }; return r; } fn f2(): C1 { var r: C1 = C1 { a: 1, b: 2, c: 3 }; return r; }\n' > "$F"
say "W10 the structs of one line are sized" "0 cyr_val2 f1 cyr_val3 f2" "$(rc=0; o=$(in_proj "$W/cyrius" header src/m.cyr 2> /dev/null) || rc=$?; echo "$rc $(echo "$o" | sed -n 's/^\(cyr_val[23]\) \(f[12]\)(.*/\1 \2/p' | tr '\n' ' ' | sed 's/ $//')")"

# ── W11 (D-a13): below `mod NAME;`
named() {
    printf "$3" > "$F"
    if [ "$nm_ok" = 1 ]; then say "$1, the object's own symbols" "${4:-$2}" "$(by_object)"; fi
    say "$1, cyrius header" "${5:-$2}" "$(by_header)"
    say "$1, cyrius coverage" "$2" "$(by_coverage)"
    say "$1, cyrius api-surface" "$2" "$(by_api)"
    say "$1, cyrdoc" "${6:-$2}" "$(by_cyrdoc)"
    say "$1, cyrius type-audit" "${6:-$2}" "$(by_audit)"
}
printf 'mod net;\nfn dial(a): i64 { return a; }\nmod tel;\nfn dial(a): i64 { return a; }\n' > "$F"
say "W11 the filed file, cyrius header" "net_dial tel_dial" "$(by_header)"
say "W11 the filed file, cyrdoc" "net_dial tel_dial" "$(by_cyrdoc)"
say "W11 the filed file, cyrdoc --check" "2|  undocumented: net_dial|  undocumented: tel_dial|0 documented, 2 undocumented (2 total)|" "$(chk)"
say "W11 the filed file's snapshot" "m::net_dial/1 m::tel_dial/1" "$(by_api > /dev/null; words < "$P/docs/api-surface.snapshot")"
# a fn removed is named as removed, rc 1: its twin below the other mod hides nothing
printf 'mod net;\nfn dial(a): i64 { return a; }\nmod tel;\nfn hang(a): i64 { return a; }\n' > "$F"
say "W11 one of the two removed" "1 m::tel_dial/1" "$(rc=0; o=$(in_proj "$W/api" --scope project 2>&1) || rc=$?; echo "$rc $(echo "$o" | grep -o 'm::[a-z_]*dial/1' | sort -u | tr '\n' ' ' | sed 's/ $//')")"
every11="object;\nfn f0$B mod net; fn f1$B fn f2$B mod\n  tel ; pub fn f1$B\n"
named "W11 two mods on the fns' lines" "f0 net_f1 net_f2 tel_f1" "$every11"
named "W11 a _ opens the mod's name, not the fn's" "_in_f1" "object;\nmod _in; fn f1$B fn _f2$B\n" "_in__f2 _in_f1"
named "W11 a main below a mod" "net_f1 net_main" "object;\nmod net;\nfn f1$B fn main() { return 0; }\n"
named "W11 a method has no mod in its name" "net_f1" "object;\nmod net;\nstruct Sx { a; } impl Sx { fn m1(self) { return 1; } }\nfn f1$B\n" "Sx_m1 net_f1" "" "m1 net_f1"
printf 'mod net;\nfn g1<T>(a: T) { return a; }\nvar r = net_g1<i64>(3);\nsyscall(60, r);\n' > "$F"
if ( cd "$P" && "$CC" < src/m.cyr > "$W/m.bin" 2> "$W/m.err" ); then ok "W11 premise: the generic is called by its mod's name"; else bad "W11 premise: $(grep -m1 '^error' "$W/m.err")"; fi
say "W11 a generic" "net_g1 net_g1 net_g1" "$(by_api) $(by_cyrdoc) $(by_audit)"
# what a #derive generates: above the mod, below it, and a `_` fn of the codecs', which is no surface
D='struct P { x; }\nmod net;\n#derive(accessors)\nstruct Q { y; }\n#derive(Serialize)\nenum E { A; B; }\n'
printf "object;\ninclude \"lib/string.cyr\"\ninclude \"lib/alloc.cyr\"\ninclude \"lib/str.cyr\"\ninclude \"lib/vec.cyr\"\ninclude \"lib/fmt.cyr\"\n#derive(accessors)\n${D}fn f1$B\n" > "$F"
want="P_set_x P_x net_E_from_json_str net_E_to_json net_E_to_json_a net_Q_set_y net_Q_y net_f1"
if [ "$nm_ok" = 1 ]; then say "W11 what a #derive generates, the object's own symbols" "$want" "$(by_object | tr ' ' '\n' | grep -E '^(P|net)_[^_]' | words)"; fi
say "W11 what a #derive generates, cyrius api-surface" "$want" "$(by_api)"

# ── W12: the arms of a conditional
A='#ifdef NO_SUCH\nfn f0(a) {\n#else\nfn f1(a) {\n#endif\n    return a;\n}\n'
# arms <row> <the tools' names> <the object's> <source>
arms() { named "$1" "$2" "$4" "$3"; say "$1, the LSP" "$2" "$(by_lsp 12)"; }
arms "W12 a mod below the pair" "net_f0 net_f1 tel_dial" "net_f1 tel_dial" "object;\nmod net;\n${A}mod tel;\nfn dial$B\n"
arms "W12 a statement below the pair" "dial net_f0 net_f1" "dial net_f1" "object;\nmod net;\nvar g = 0;\n${A}g = 1;\nfn dial$B\n"
arms "W12 arms inside a body" "dial net_f1" "dial net_f1" "object;\nmod net;\nvar g = 0;\nfn f1(a) {\n#ifdef NO_SUCH\n    if (a == 1) {\n#else\n    if (a == 2) {\n#endif\n        return 3;\n    }\n    return a;\n}\ng = 1;\nfn dial$B\n"
arms "W12 arms that close a brace" "net_dial net_f1" "net_dial net_f1" "object;\nmod net;\nfn f1(a) {\n#ifdef NO_SUCH\n    return 1;\n}\n#else\n    return 2;\n}\n#endif\nfn dial$B\n"
arms "W12 a value and a body with an arm for each" "net_dial net_f1" "net_dial net_f1" "object;\nmod net;\nvar c2 = 4;\nvar x =\n#ifdef NO_SUCH\n    1;\n#else\n    c2;\n#endif\nfn f1(a)\n#ifdef NO_SUCH\n{ return 1; }\n#else\n{ return 2; }\n#endif\nfn dial$B\n"
arms "W12 a mod one arm ends" "dial net_f1" "net_f1" "object;\nmod net;\nvar g = 0;\n#ifdef NO_SUCH\ng = 1;\nfn dial$B\n#else\nfn f1$B\n#endif\n"
arms "W12 #elif" "net_f0 net_f1 net_f2 tel_dial" "net_f1 tel_dial" "object;\nmod net;\nvar g = 0;\n#define PV 2\n#if PV == 1\nfn f0(a) {\n#elif PV == 2\nfn f1(a) {\n#else\nfn f2(a) {\n#endif\n    return a;\n}\nmod tel;\nfn dial$B\n"
arms "W12 a statement below an #elif" "dial net_f0 net_f1" "dial net_f1" "object;\nmod net;\nvar g = 0;\n#define PV 2\n#if PV == 1\nfn f0(a) {\n#elif PV == 2\nfn f1(a) {\n#endif\n    return a;\n}\ng = 1;\nfn dial$B\n"
arms "W12 two conditionals with no #else" "dial net_f0 net_f1" "dial net_f1" "object;\nmod net;\nvar g = 0;\n#ifdef NO_SUCH\nfn f0(a) {\n#endif\n# the one compiled\n#ifndef NO_SUCH\nfn f1(a) {\n#endif\n    return a;\n}\ng = 1;\nfn dial$B\n"
arms "W12 three conditionals with no #else" "dial net_f0 net_f1 net_f2" "dial net_f1" "object;\nmod net;\nvar g = 0;\n#ifdef NO_SUCH\nfn f0(a) {\n#endif\n#ifdef NO_SUCH_2\nfn f2(a) {\n#endif\n#ifndef NO_SUCH\nfn f1(a) {\n#endif\n    return a;\n}\ng = 1;\nfn dial$B\n"
arms "W12 a pair in one of two conditionals" "dial net_f0 net_f1 net_f2" "dial net_f1" "object;\nmod net;\nvar g = 0;\n#ifdef NO_SUCH\n#ifdef NO_SUCH_2\nfn f0(a) {\n#else\nfn f2(a) {\n#endif\n#endif\n#ifndef NO_SUCH\nfn f1(a) {\n#endif\n    return a;\n}\ng = 1;\nfn dial$B\n"
# (cyrdoc and the audit list methods, so m1 below)
every "W12 an impl closed in each arm" "f1" "object;\nstruct Sx { a; }\nimpl Sx {\n    fn m1(self) { return 1; }\n#ifdef NO_SUCH\n}\n#else\n    fn m2(self) { return 2; }\n}\n#endif\nfn f1$B\n" "f1 m1 m2" "Sx_m1 Sx_m2 f1"
W12P="object;\nprivate;\npub\n${A}fn f3$B pub fn f2$B\n"
printf "$W12P" > "$F"
say "W12 a pub above the pair, cyrius header" "f0 f1 f2" "$(by_header)"
say "W12 a pub above the pair, cyrius coverage" "f0 f1 f2" "$(by_coverage)"
say "W12 a pub above the pair, cyrius api-surface" "f0 f1 f2" "$(by_api)"
printf "object;\nmod net;\n${A}#derive(accessors)\nstruct Q { y; }\nfn f2$B\n" > "$F"
want="net_Q_set_y net_Q_y net_f1 net_f2"
if [ "$nm_ok" = 1 ]; then say "W12 what a #derive generates below the pair, the object's own symbols" "$want" "$(by_object)"; fi
say "W12 what a #derive generates below the pair, cyrius api-surface" "net_Q_set_y net_Q_y net_f0 net_f1 net_f2" "$(by_api)"
Y='struct S3 { x; y; z; }\nenum E3 { M6; M7 = 2; }\nvar h1 = 1;\nconst H2 = 2;\nvar h3 = 3;\n'
printf "$A$Y" > "$F"
if ( cd "$P" && "$CC" < src/m.cyr > "$W/m.bin" 2> "$W/m.err" ); then ok "W12 premise: the file compiles"; else bad "W12 premise: $(grep -m1 '^error' "$W/m.err")"; fi
say "W12 the vars below the pair" "h1 h3" "$(by_lsp 13)"
say "W12 the struct, the enum and its members below the pair" "E3 M6 M7 S3" "$(by_lsp '10|22|23')"
sized() { rc=0; o=$(in_proj "$W/cyrius" header src/m.cyr 2> /dev/null) || rc=$?; echo "$rc $(echo "$o" | sed -n 's/^\(cyr_val[23]\) \(f[2-9]\)(.*/\1 \2/p' | tr '\n' ' ' | sed 's/ $//')"; }
printf "object;\n${A}struct S3 { x; y; z; }\nfn f2(): S3 { var r: S3 = S3 { x: 1, y: 2, z: 3 }; return r; }\n" > "$F"
say "W12 a struct below the pair is sized" "0 cyr_val3 f2" "$(sized)"

# ── W13: two conditionals with code between them, each opening a brace and one `}` below: f0's stays open
O='#ifdef NO_SUCH\nfn f0(a) {\n#endif\nvar mid = 1;\n#ifndef NO_SUCH\nfn f1(a) {\n#endif\n    return a;\n}\n'
arms "W13 a mod below them" "net_f0 net_f1 tel_dial" "net_f1 tel_dial" "object;\nmod net;\n${O}mod tel;\nfn dial$B\n"
printf "object;\n${O}struct S3 { x; y; z; }\nfn f2(): S3 { var r: S3 = S3 { x: 1, y: 2, z: 3 }; return r; }\n" > "$F"
say "W13 a struct below them is sized" "0 cyr_val3 f2" "$(sized)"
printf "object;\n${O}union U2 { x; y: i32; }\nenum E4 { M8; }\nstruct S4 { u: U2; v: U2; w; }\nfn f2(): S4 { var r: S4; return r; }\n" > "$F"
if ( cd "$P" && "$CC" < src/m.cyr > "$W/m.o" 2> "$W/m.err" ); then ok "W13 premise: the union's file compiles"; else bad "W13 premise: $(grep -m1 '^error' "$W/m.err")"; fi
say "W13 a union below them is sized" "0 cyr_val3 f2" "$(sized)"
printf "${O}enum E3 { M6; M7 = 2; }\n" > "$F"
say "W13 an enum and its members below them" "E3 M6 M7" "$(by_lsp '10|22')"
printf "struct Sx { a; }\n${O}impl Sx { fn m1(self) { return 1; } }\nvar h1 = 1;\n" > "$F"
say "W13 a var below an impl below them" "h1" "$(by_lsp 13 | tr ' ' '\n' | grep '^h' | words)"

echo ""
if [ "$GATE_FAILS" != 0 ]; then echo "FAIL: $G — $GATE_FAILS of $((GATE_ROWS + GATE_FAILS)) rows"; exit 1; fi
if [ "$nm_ok" = 0 ]; then echo "SKIP: $G — $GATE_ROWS rows passed; the object's own symbols were not read (no nm, or not x86_64 Linux)"; exit 77; fi
[ "$GATE_ROWS" -ge 285 ] || { echo "FAIL: $G — $GATE_ROWS rows ran, fewer than the 285 written"; exit 1; }
echo "PASS: $G — $GATE_ROWS rows: each tool names the fns the object holds"
exit 0
