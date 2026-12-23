#!/bin/sh
# backend_questions_answered.sh — 6.8.1
#
# SHARED CODE ASKS A BACKEND WHAT IT MEANS, AND EVERY BACKEND ANSWERS EVERY QUESTION ITSELF.
#
# WHY. Through 6.8.0 the shared half of the compiler asked one thing of its backend, `_AARCH64_BACKEND`, on 27 lines
# that meant ten different things: may an x86 byte-pattern pass run, is the code made of 4-byte words, is the hidden
# struct-return pointer argument 0, which exit numbers end the process ... It was 0 on x86 and on cx alike, so
# `== 0` read as "x86" scanned cx bytecode for x86 instructions until 6.6.5, and for a third architecture neither
# value is right: 1 puts the return pointer in a register that is aarch64's own, 0 runs the x86 passes over its code.
# The dead-code half (runtime.cyr) passed the same thing about as a boolean, `a64`. Now each line asks a named
# question (src/backend/common/target.cyr lists them) and there is no default.
#
# Rows:
#   gone      no code line under src/ names `_AARCH64_BACKEND`, or another `_<ARCH>_BACKEND`, and the shared half of the
#             backend (src/backend/common/) has no `a64`
#   name      `_BACKEND_NAME` is text for messages: outside the backends only `_backend_msg` reads it
#   answered  every question shared code asks is defined once in every backend that is asked it (cx is not asked what
#             runtime.cyr asks, and dce_words.cyr asks the backends that include it), never in a shared file (that would
#             be a default), and is in target.cyr's list
#   refuses   a backend without the answer does not build, and the error names the question: each one in turn taken out
#             of a copy of the aarch64 backend, its driver compiled by $CYCC
#
# MUTATION (programs/dev/mutate.cyr runs these): the old test back in one shared line; the boolean back in runtime.cyr;
# a line that tests the name; an answer missing in cx; one of dce_words.cyr's missing in riscv64; a default in the shared
# file; a question nobody described.
# mutant: test_back src/frontend/parse/state.cyr - "fn _rp_retract(S): i64 {\n    if (_BACKEND_X86_CODE == 0) { return 0; }" => "var _AARCH64_BACKEND = 0;\nfn _rp_retract(S): i64 {\n    if (_AARCH64_BACKEND != 0) { return 0; }" -> "gone: src/frontend/parse/state.cyr"
# mutant: boolean_back src/backend/common/runtime.cyr - "fn _dce_compact_why(S): i64 {" => "fn _dce_compact_why(S): i64 {\n    var a64 = 1 - _BACKEND_X86_CODE;" -> "gone: src/backend/common/runtime.cyr"
# mutant: name_tested src/frontend/parse/state.cyr _rp_retract "if (_BACKEND_X86_CODE == 0) { return 0; }" => "if (load8(_BACKEND_NAME) == 97) { return 0; }" -> "name: src/frontend/parse/state.cyr"
# mutant: cx_silent src/backend/cx/emit.cyr - "var _BACKEND_WORD_CODE = 1;" => "" -> "answered: src/backend/cx defines _BACKEND_WORD_CODE 0 times"
# mutant: jump_unread src/backend/riscv64/fixup.cyr - "fn _backend_jump_at(coff, end): i64 {" => "fn _rv_jump_at(coff, end): i64 {" -> "answered: src/backend/riscv64 defines _backend_jump_at 0 times"
# mutant: a_default src/backend/common/target.cyr - "fn _backend_msg(pre, post): i64 {" => "fn _backend_exit_nr(n): i64 { return 0; }\nfn _backend_msg(pre, post): i64 {" -> "answered: src/backend/common/target.cyr defines _backend_exit_nr"
# mutant: undescribed src/backend/common/target.cyr - "#   _BACKEND_JUMP_TABLE    1:" => "#   (one more)             1:" -> "answered: _BACKEND_JUMP_TABLE is not in"
# CHANGELOG [6.8.1]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=backend_questions_answered
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
TG=src/backend/common/target.cyr
[ -f "$TG" ] || { echo "FAIL: $G: $TG is missing"; exit 1; }

# Every identifier of src/'s code, comments and string texts off: `<file> <identifier>`, and what a line at column 0
# defines: `<file> <identifier>` in defs.
find src -name '*.cyr' | sort > "$T/files"
NF=$(wc -l < "$T/files" | tr -d ' ')
: > "$T/defs"
xargs awk -v defs="$T/defs" '
    FNR == 1 { q = 0 }
    {
        l = $0; o = ""; n = length(l)
        for (i = 1; i <= n; i++) {
            c = substr(l, i, 1)
            if (q) { if (c == "\\") i++; else if (c == "\"") q = 0; continue }
            if (c == "\"") { q = 1; o = o " "; continue }
            if (c == "\047") { i += (substr(l, i + 1, 1) == "\\") ? 3 : 2; o = o " "; continue }
            if (c == "#") break
            o = o c
        }
        d = o
        if (sub(/^(pub |private )?(var|fn) /, "", d)) { sub(/[^A-Za-z0-9_].*/, "", d); print FILENAME, d >> defs }
        gsub(/[^A-Za-z0-9_]+/, " ", o); m = split(o, w, " ")
        for (i = 1; i <= m; i++) if (w[i] ~ /^[A-Za-z_]/) print FILENAME, w[i]
    }' < "$T/files" > "$T/ids"
NI=$(wc -l < "$T/ids" | tr -d ' ')
[ "$NF" -ge 60 ] && [ "$NI" -ge 200000 ] && ok "read: $NI names in $NF files of src/" \
    || bad "read: only $NI names in $NF files of src/ — the reader is blind"

# ── gone ─────────────────────────────────────────────────────────────────────────────────────
awk '$2 ~ /^_[A-Z0-9]+(_[A-Z0-9]+)*_BACKEND$/ || ($2 == "a64" && $1 ~ /^src\/backend\/common\//)' "$T/ids" | sort | uniq -c > "$T/old"
while read -r n f id; do bad "gone: $f names $id $n times (ask a question of $TG, or add one)"; done < "$T/old"
[ -s "$T/old" ] || ok "gone: no _<ARCH>_BACKEND in src/, no a64 in src/backend/common/"

# ── name ─────────────────────────────────────────────────────────────────────────────────────
# The backends: the directories whose emit.cyr says its name, one per driver.
awk '$2 == "_BACKEND_NAME" { sub(/\/[^\/]*$/, "", $1); print $1 }' "$T/defs" | sort > "$T/be"
NB=$(wc -l < "$T/be" | tr -d ' ')
[ "$NB" -ge 3 ] && [ "$(sort -u "$T/be" | wc -l | tr -d ' ')" = "$NB" ] && ok "backends: $(tr '\n' ' ' < "$T/be")" || bad "backends: $NB found by _BACKEND_NAME, floor 3, each once: $(tr '\n' ' ' < "$T/be")"
for d in src/main*.cyr; do
    n=0; while read -r b; do n=$((n + $(grep -cxF "include \"$b/emit.cyr\"" "$d" || true))); done < "$T/be"
    [ "$n" = 1 ] || bad "backends: $d includes $n of them (want one)"
done
awk 'NR == FNR { be[$1] = 1; next } { d = $1; sub(/\/[^\/]*$/, "", d); if (!(d in be)) print }' "$T/be" "$T/ids" > "$T/shared"
grep ' _BACKEND_NAME$' "$T/shared" | grep -v "^$TG " | sort -u > "$T/nm" || true
while read -r f _; do bad "name: $f reads _BACKEND_NAME (it is what messages say, never a test: ask a question)"; done < "$T/nm"
[ -s "$T/nm" ] || ok "name: only _backend_msg reads _BACKEND_NAME"

# ── answered ─────────────────────────────────────────────────────────────────────────────────
Q='(_BACKEND_[A-Z0-9_]+|_backend_[a-z0-9_]+)'
awk -v q="^$Q\$" '$2 ~ q && $2 != "_backend_msg" { print $2 }' "$T/shared" | sort -u > "$T/asked"
NQ=$(wc -l < "$T/asked" | tr -d ' ')
# What a backend is asked: not a question only a file it is built without has.
RT=src/backend/common/runtime.cyr
DW=src/backend/common/dce_words.cyr
NW=0
while read -r b; do
    no1=-; no2=$DW
    [ "$b" = src/backend/cx ] && no1=$RT
    grep -qxF "include \"$DW\"" "$b"/*.cyr && { no2=-; NW=$((NW + 1)); }
    awk -v q="^$Q\$" -v a="$no1" -v b="$no2" '$2 ~ q && $2 != "_backend_msg" && $1 != a && $1 != b { print $2 }' "$T/shared" | sort -u > "$T/asked_${b##*/}"
done < "$T/be"
NX=$(wc -l < "$T/asked_cx" | tr -d ' ')
r0=$GATE_FAILS
[ "$NQ" -ge 15 ] && [ "$NX" -ge 12 ] || bad "answered: $NQ questions read from shared code, $NX of them outside runtime.cyr, floors 15 and 12"
[ "$NW" -ge 2 ] && grep -qx _backend_jump_at "$T/asked_aarch64" || bad "answered: $NW backends include $DW (floor 2), or its question was not read"
while read -r b; do
    while read -r id; do
        n=$(awk -v b="$b/" -v id="$id" 'index($1, b) == 1 && $2 == id' "$T/defs" | wc -l | tr -d ' ')
        [ "$n" = 1 ] || bad "answered: $b defines $id $n times (want once: every backend answers for itself)"
    done < "$T/asked_${b##*/}"
done < "$T/be"
awk 'NR == FNR { be[$1] = 1; next } { d = $1; sub(/\/[^\/]*$/, "", d); if (!(d in be)) print }' "$T/be" "$T/defs" \
    | awk -v q="^$Q\$" '$2 ~ q && $2 != "_backend_msg"' > "$T/dflt"
while read -r f id; do bad "answered: $f defines $id, a default for the backend that forgets it"; done < "$T/dflt"
while read -r id; do grep -qE "^#   $id[ (]" "$TG" || bad "answered: $id is not in $TG's list"; done < "$T/asked"
[ "$GATE_FAILS" = "$r0" ] && ok "answered: $NQ questions, by all $NB backends (cx: $NX; dce_words.cyr's by $NW)"

# ── refuses ──────────────────────────────────────────────────────────────────────────────────
mkdir "$T/t" && cp -R src "$T/t/src" && ln -s "$ROOT/lib" "$T/t/lib" || { echo "FAIL: $G: cannot copy src/"; exit 1; }
A=src/backend/aarch64
rc=0; ( cd "$T/t" && "$CC" < src/main_aarch64.cyr ) > "$T/out" 2> "$T/err" || rc=$?
[ "$rc" = 0 ] && [ -s "$T/out" ] && ok "refuses: the copy builds with every answer" || bad "refuses: the untouched copy does not build: rc $rc: $(grep -m1 '^error' "$T/err" || true)"
nr=0
while read -r id; do
    for f in emit fixup; do sed -e "s/^var $id = /var _gone = /" -e "s/^fn $id(/fn _gone(/" "$A/$f.cyr" > "$T/t/$A/$f.cyr"; done
    rc=0; ( cd "$T/t" && "$CC" < src/main_aarch64.cyr ) > "$T/out" 2> "$T/err" || rc=$?
    if [ "$rc" != 0 ] && [ "$rc" -lt 128 ] && grep -q "undefined \(variable\|function\) '$id'" "$T/err"; then nr=$((nr + 1))
    else bad "refuses: aarch64 without $id: rc $rc, $(wc -c < "$T/out" | tr -d ' ') bytes, no 'undefined .. $id'"; fi
done < "$T/asked_aarch64"
[ "$nr" = "$NQ" ] && ok "refuses: the aarch64 driver without an answer does not build, each of the $nr named"

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS $G: $NQ questions, each answered by every one of the $NB backends asked, none by a default; no shared line tests the architecture"
exit 0
