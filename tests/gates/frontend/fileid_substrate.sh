#!/bin/sh
# tests/gates/frontend/fileid_substrate.sh — v6.5.0 Phase 1 (public/private visibility)
#
# Asserts the per-fn ORIGIN-FILE substrate is correct: every `fn` is attributed to the
# source file its `fn` keyword appears in. Phase 2 turns that into a visibility
# boundary, so if this partitioning is wrong, `private` silently mis-scopes — a fn
# would be judged same-file as one it has never shared a file with.
#
# WHY THIS GATE EXISTS AT PHASE 1, before anything reads the table for a decision:
# a "recorded, not enforced" phase is exactly how a table becomes write-only. The
# v6.4.82 closeout audit found `_fnt_is_async` had one occurrence of its getter
# repo-wide — its own definition — lazily allocating 256 KB that nothing ever read.
# So the substrate ships with its own reader (`CYRIUS_FILEID_DUMP=1`) and its own
# gate rather than being justified retroactively by a later phase.
#
# THE ASSERTIONS ARE RELATIONAL, not absolute. File ids are assigned in include order
# and would shift the moment anything about the preprocessor's marker emission
# changes; pinning literal ids would make this a brittle test of an implementation
# detail. What must hold is the PARTITION: same file => same id, different file =>
# different id. That is the property visibility actually depends on.
#
# mutant: map_never_grows src/frontend/lex/filemap.cyr _fm_room "if (_fm_count < _fm_cap) { return 0; }" => "if (_fm_count >= 0) { return 0; }" -> "6c an error past 1024 spans"
# mutant: names_one_band src/frontend/lex/filemap.cyr _fm_name_room "_fm_str_gap = _fm_str_pos; _fm_str_pos = b2;" => "" -> "6f an error past 32 KB of names"
# mutant: private_one_band src/frontend/parse/vis.cyr _PRIV_FILE "return (load8(_priv_more + fid / 8) >> (fid % 8)) & 1;" => "return 0;" -> "6d a private fn past 32 KB of names"

set -e
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"
CC="${CYCC:-${CC:-$ROOT/build/cycc}}"
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir

if [ ! -x "$CC" ]; then
    printf "  SKIP: fileid-substrate — %s not built\n" "$CC"
    exit 77
fi

T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: fileid_substrate: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/lib"

# THE FIXTURE DELIBERATELY USES THE TWO SHAPES THAT BREAK A NAIVE MAP.
# The first cut of this gate used a FLAT, includes-first main source with no nested
# include — the one arrangement where the partition holds even when the underlying
# marker stream is wrong. It passed while `alloc_init` and `atomic_cas` (different
# files) shared an id in cycc's own build. Same class as the v6.4.80 finding that
# 251/251 byte-identical meant the corpus had ZERO coverage of the failing shape.
#
#   (a) NESTED include  — one.cyr includes two.cyr and then defines a fn AFTER it.
#                         Without a resume marker, one.cyr's tail inherits two.cyr's id.
#   (b) CODE BEFORE the first include — main source defines a fn, then includes, then
#                         defines more. Without resume markers the main source splits.
cat > "$T/lib/two.cyr" <<'EOF'
fn fid_two_gamma(): i64 { return 3; }
EOF
cat > "$T/lib/one.cyr" <<'EOF'
fn fid_one_alpha(): i64 { return 1; }
include "lib/two.cyr"
fn fid_one_beta(): i64 { return 2; }
EOF
cat > "$T/m.cyr" <<'EOF'
fn fid_main_zeta(): i64 { return 0; }
include "lib/one.cyr"
fn fid_main_delta(): i64 { return 4; }
fn fid_main_eps(): i64 { return 5; }
fn main(): i64 { return fid_one_alpha() + fid_two_gamma() + fid_main_delta() + fid_main_eps() + fid_main_zeta(); }
EOF

# The dump prints "<fileid> <fnname>" per definition, to stderr.
( cd "$T" && cat m.cyr | CYRIUS_FILEID_DUMP=1 "$CC" >/dev/null 2>dump.txt ) || true
D="$T/dump.txt"
[ -s "$D" ] || { echo "  FAIL: fileid-substrate — CYRIUS_FILEID_DUMP produced no output"; exit 1; }

# Dump format is `<fileid> <P|-> <name>`: the visibility column was added in Phase 2
# and this matcher was not updated with it, so every lookup silently returned empty.
fid() { grep -E "^-?[0-9]+ [P-] $1\$" "$D" | awk '{print $1}' | head -1; }

A=$(fid fid_one_alpha);  B=$(fid fid_one_beta)
G=$(fid fid_two_gamma)
Z=$(fid fid_main_zeta)
Dl=$(fid fid_main_delta); E=$(fid fid_main_eps)

for v in "one_alpha:$A" "one_beta:$B" "two_gamma:$G" "main_zeta:$Z" "main_delta:$Dl" "main_eps:$E"; do
    [ -n "${v#*:}" ] || { echo "  FAIL: fileid-substrate — no id recorded for ${v%%:*}"; exit 1; }
done

fail=0
# 1. Same file => same id. This is the assertion a broken stamp breaks first.
# (a) one.cyr's fns straddle a NESTED include — this is the assertion the flat
#     fixture could never make, and the one that was live-broken.
[ "$A" = "$B" ]   || { echo "  FAIL: fileid-substrate — one.cyr split across a NESTED include ($A vs $B)"; fail=1; }
[ "$Dl" = "$E" ]  || { echo "  FAIL: fileid-substrate — same-file fns disagree (main: $Dl vs $E)"; fail=1; }
# (b) the main source straddles its include — zeta is before it, delta/eps after.
[ "$Z" = "$Dl" ]  || { echo "  FAIL: fileid-substrate — main source split across its include ($Z before vs $Dl after)"; fail=1; }

# 2. Different file => different id. A stamp that returns a constant passes (1) and
#    fails here, which is why both directions are asserted.
[ "$A" != "$G" ]  || { echo "  FAIL: fileid-substrate — one.cyr and two.cyr share id $A"; fail=1; }
[ "$A" != "$Dl" ] || { echo "  FAIL: fileid-substrate — one.cyr and the main source share id $A"; fail=1; }
[ "$G" != "$Dl" ] || { echo "  FAIL: fileid-substrate — two.cyr and the main source share id $G"; fail=1; }
# The leak direction: one.cyr's tail must NOT inherit the id of the file it included.
[ "$B" != "$G" ]  || { echo "  FAIL: fileid-substrate — one.cyr's post-include tail LEAKED two.cyr's id ($B)"; fail=1; }

# 3. Nothing may be unrecorded. The dump prints the recorded word less 1, so -1 is a definition nothing
#    stamped; every line has a file (the map grows: rows 6a - 6g), so no definition may print it.
for v in "$A" "$B" "$G" "$Z" "$Dl" "$E"; do
    [ "$v" -ge 0 ] 2>/dev/null || { echo "  FAIL: fileid-substrate — unrecorded id '$v' for a plain definition"; fail=1; }
done

# 4. Exactly three distinct files are involved, so exactly three distinct ids.
DISTINCT=$(printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$A" "$B" "$G" "$Z" "$Dl" "$E" | sort -u | wc -l | tr -d ' ')
[ "$DISTINCT" = "3" ] || { echo "  FAIL: fileid-substrate — expected 3 distinct file ids, got $DISTINCT"; fail=1; }

# 5. (6.7.20) MANY SPANS: a file's span is found by bisecting the file map (`_fm_span`, src/frontend/lex/filemap.cyr),
#    not by walking every entry, so the partition is asserted at every position of a map of ~150 entries — 60 files
#    each included from the main source between fns of its own, every fourth one with a NESTED include between its
#    two fns (a resume marker each). fa_K / fb_K straddle the nested include: one id; every file its own id; the
#    main source's 60 fns one id. And FM_SITE, the same lookup for a diagnostic: an error in the 38th file, in a
#    nested one and on the main source's last line each names its file and line. Mutations (2026-12-12, a scratch
#    tree): `_fm_span` answering the entry after the right one -> RED (1, 5a, 5b, 5c); the bisection stopping one
#    entry short (`lo < hi - 1`) -> RED (1, 4, 5a, 5d).
mkdir -p "$T/ms/lib"
K=0
while [ $K -lt 60 ]; do
    {
        printf 'fn fa_%d(): i64 { return %d; }\n' $K $K
        if [ $((K % 4)) = 1 ]; then
            printf 'include "lib/n%d.cyr"\n' $K
            printf 'fn nn_%d(): i64 { return %d; }\n' $K $K > "$T/ms/lib/n$K.cyr"
        fi
        printf 'fn fb_%d(): i64 { return %d; }\n' $K $K
    } > "$T/ms/lib/f$K.cyr"
    printf 'fn mz_%d(): i64 { return %d; }\ninclude "lib/f%d.cyr"\n' $K $K $K >> "$T/ms/m.cyr"
    K=$((K + 1))
done
printf 'fn main(): i64 { return fa_59() + fb_0() + mz_30(); }\nsyscall(60, main());\n' >> "$T/ms/m.cyr"
( cd "$T/ms" && CYRIUS_FILEID_DUMP=1 "$CC" < m.cyr > /dev/null 2> dump.txt ) || true
D5="$T/ms/dump.txt"
fid5() { grep -E "^-?[0-9]+ [P-] $1\$" "$D5" | awk '{print $1}' | head -1; }
M0=$(fid5 main); bad5=""
K=0
while [ $K -lt 60 ]; do
    a=$(fid5 fa_$K); b=$(fid5 fb_$K); z=$(fid5 mz_$K)
    if [ -z "$a" ] || [ "$a" != "$b" ]; then bad5="$bad5 f$K($a/$b)"; fi
    if [ "$z" != "$M0" ]; then bad5="$bad5 mz_$K($z)"; fi
    if [ $((K % 4)) = 1 ]; then n=$(fid5 nn_$K); if [ -z "$n" ] || [ "$n" = "$a" ]; then bad5="$bad5 n$K($n)"; fi; fi
    K=$((K + 1))
done
DIST5=$(grep -E '^-?[0-9]+ [P-] (fa|nn)_[0-9]+$' "$D5" | awk '{print $1}' | sort -u | wc -l | tr -d ' ')
NEG5=$(grep -cE '^-' "$D5" || true)
if [ -n "$bad5" ] || [ "$DIST5" != 75 ] || [ -z "$M0" ] || [ "$NEG5" != 0 ]; then
    echo "  FAIL: fileid-substrate — 5a many spans: partition broken:${bad5:- none}; $DIST5 distinct file ids (want 75), $NEG5 negative"; fail=1
fi
# 5b-5d: FM_SITE names the file and line of a diagnostic at three positions of the map.
site5() {   # site5 <row> <file to break> <its new text> <expected error prefix>
    rm -rf "$T/ms2"; cp -R "$T/ms" "$T/ms2"; printf '%b' "$3" > "$T/ms2/$2"
    ( cd "$T/ms2" && "$CC" < m.cyr > /dev/null 2> err.txt ) || true
    grep -qF "$4" "$T/ms2/err.txt" || { echo "  FAIL: fileid-substrate — $1: want '$4', got: $(grep -m1 error "$T/ms2/err.txt")"; fail=1; }
}
site5 5b lib/f37.cyr 'fn fa_37(): i64 { return 37; }\nfn fb_37(): i64 { return undefined_37; }\n' "error:lib/f37.cyr:2:"
site5 5c lib/n41.cyr '\nfn nn_41(): i64 { return undefined_41; }\n' "error:lib/n41.cyr:2:"
printf 'fn late(): i64 { return undefined_late; }\n' >> "$T/ms/m.cyr"
site5 5d lib/f0.cyr 'fn fa_0(): i64 { return 0; }\nfn fb_0(): i64 { return 0; }\n' "error:<source>:123:"

# 6. (6.7.22) MORE SPANS AND NAMES THAN THE FIRST TABLES HOLD. 3,000 repeated includes (an include-once skip costs a
#    span) put everything below them past the map's first 1,024 entries (and past the bytes spare after them), and 200
#    files under a 203-byte directory put the last names past the first 32 KB, where 1,500 globals fill the table that
#    follows those (the deferred initializers'). 6g: the cx target's scope check reads every name. Through 6.7.21 the rest of the stream then counted as the last mapped file's
#    under one warning: 6a / 6d compiled and ran (a `private` fn of another file), 6c / 6f named `<source>` and a wrong
#    line. Each row: the rc, and the first error line (or the exit status of a program that builds).
# Its mutants are the header's: no growth, no second band of names, no `private` bit for a file named in it.
mkdir -p "$T/mm/lib"
LD=lib/$(printf 'd%.0s' $(seq 1 99))/$(printf 'e%.0s' $(seq 1 99))
mkdir -p "$T/mm/$LD"
printf 'fn f0(): i64 { return 0; }\n' > "$T/mm/lib/f0.cyr"
for d in lib "$LD"; do
    printf 'private\nfn hid(): i64 { return 9; }\nvar pg = 3;\npub fn seen(): i64 { return hid() + pg; }\n' > "$T/mm/$d/priv.cyr"
    printf 'fn bad(): i64 {\n    return zzz;\n}\n' > "$T/mm/$d/bad.cyr"
done
awk 'BEGIN { for (i = 0; i < 3000; i++) print "include \"lib/f0.cyr\"" }' > "$T/mm/spans"
: > "$T/mm/names"
K=0
while [ $K -lt 200 ]; do
    printf 'fn n%d(): i64 { return %d; }\n' $K $K > "$T/mm/$LD/n$K.cyr"
    printf 'include "%s/n%d.cyr"\n' "$LD" $K >> "$T/mm/names"
    K=$((K + 1))
done
NB=$(awk '{ n += length($2) - 1 } END { print n }' "$T/mm/names")
awk 'BEGIN { for (i = 0; i < 1500; i++) printf "var gg%d = 0;\n", i }' >> "$T/mm/names"
[ "$NB" -gt 32768 ] || { echo "  FAIL: fileid-substrate — 6: the long names take $NB bytes, want more than 32768"; fail=1; }
MCC=$CC
many() {   # many <row> <prelude> <printf-fmt of the rest> <want: an error line's head, or an exit status>
    { cat "$T/mm/$2"; printf "$3"; } > "$T/mm/m.cyr"
    rc=0; ( cd "$T/mm" && "$MCC" < m.cyr > m.bin 2> err.txt ) || rc=$?
    if [ "$rc" = 0 ]; then chmod +x "$T/mm/m.bin"; got=0; "$T/mm/m.bin" || got=$?
    else got=$(grep -m1 '^error' "$T/mm/err.txt" || true); fi
    case "$got" in "$4"*) ;; *) echo "  FAIL: fileid-substrate — $1: want '$4', got '$got'"; fail=1 ;; esac
    if grep -q 'file map full' "$T/mm/err.txt"; then echo "  FAIL: fileid-substrate — $1: the map still reports itself full"; fail=1; fi
}
many "6a a private fn past 1024 spans" spans 'include "lib/priv.cyr"\nvar q = 1;\nsyscall(60, hid());\n' "error:<source>:3003:17: 'hid' is private to its file"
many "6b its public fn past 1024 spans" spans 'include "lib/priv.cyr"\nsyscall(60, seen());\n' 12
many "6c an error past 1024 spans" spans 'include "lib/bad.cyr"\nsyscall(60, bad());\n' "error:lib/bad.cyr:2:12: undefined variable 'zzz'"
many "6d a private fn past 32 KB of names" names "include \"$LD/priv.cyr\"\nvar q = 1;\nsyscall(60, hid());\n" "error:<source>:1703:17: 'hid' is private to its file"
many "6e its public fn past 32 KB of names" names "include \"$LD/priv.cyr\"\nsyscall(60, seen() + n199() - 199);\n" 12
many "6f an error past 32 KB of names" names "include \"$LD/bad.cyr\"\nsyscall(60, bad());\n" "error:$LD/bad.cyr:2:12: undefined variable 'zzz'"
mkdir -p "$T/mm/$LD/lib"
printf 'fn t(): i64 { return 1; }\n' > "$T/mm/$LD/lib/tls.cyr"
if "$CC" < src/main_cx.cyr > "$T/cycc_cx" 2> "$T/cx.err" && [ -s "$T/cycc_cx" ]; then
    chmod +x "$T/cycc_cx"; MCC=$T/cycc_cx
    many "6g the cx scope check past 32 KB of names" names "include \"$LD/lib/tls.cyr\"\nsyscall(60, t());\n" "error: $LD/lib/tls.cyr is outside the cx target's scope"
else echo "  FAIL: fileid-substrate — 6g: src/main_cx.cyr does not build: $(grep -m1 error "$T/cx.err")"; fail=1; fi

if [ "$fail" = "0" ]; then
    printf "  PASS: fileid-substrate — fns partition by origin file (one.cyr=%s two.cyr=%s main=%s; 60 files + 15 nested: 75 ids, diagnostics at 3 map positions)\n" "$A" "$G" "$Dl"
fi
exit $fail
