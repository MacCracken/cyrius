#!/bin/sh
# the jump-target table overflow bug (v6.3.21) regression: a function exceeding the 1023-entry x86 jump-target
# table MUST hard-error, not silently drop targets: the passes over a fn's bytes (the
# reload and dead-store passes, the register pickers) take code that a jump lands in for straight-line code
# (wrong codegen). Also asserts the boundary: a function just UNDER the cap
# still compiles. The table is x86-only.
# 6.7.18 (H): every fn of cycc's OWN source stays under 3/4 of the three per-fn x86 tables (jump targets, jump
# sources, NOP runs), measured by a probe copy of the compiler — _PARSE_FN_DEF_IMPL had saturated its jump sources.
# mutant: replay_targets_kept src/backend/x86/jump.cyr _jt_evict "if (_jie_t == 0) { return n; }" => "return n;" -> "one fn calling an #inline clamp 1,100 times"
# mutant: window_budget_off src/frontend/parse/fn/inline.cyr _inl_can_asked "if (_inl_bytes > 262144 || _inl_xs > 256) { return 0; }" => "" -> "5,000 struct temps passed"
# 6.8.5 (J): a slice subscript is two jumps where it stands (`_sl_at`), so a fn has as many ranges of dropped targets as it
# has subscripts. They are kept in the order of the code and a question halves them; the probe compiler asks each one again
# by walking them all. (That a fn of 4,000 subscripts compiles: tests/gates/frontend/slice_element_in_place.sh, K.)
# mutant: ranges_unordered src/frontend/parse/fn/generic.cyr _jir_push "load64(_jir_v + i * 16 - 16) >= s && load64(_jir_v + i * 16 - 8) > e" => "0 == 1" -> "J: a range"
# mutant: inner_kept src/frontend/parse/fn/generic.cyr _jir_push "    while (j > _jir_lo && load64(_jir_v + j * 16 - 16) >= s) { j = j - 1; }\n" => "" -> "J: a range"
# mutant: inner_counted_twice src/frontend/parse/fn/inline.cyr _jie_add "        _jie_t = _jie_t - _jie_top(2);\n" => "" -> "J: a range"
# mutant: landing_counted_twice src/frontend/parse/fn/inline.cyr _jie_add "    if (_jie_top(1) == cp) { lo = cp + 1; }" => "" -> "J: a range"
# mutant: end_included src/frontend/parse/fn/generic.cyr _jir_in "if (off < load64(_jir_v + lo * 16 - 8))" => "if (off <= load64(_jir_v + lo * 16 - 8))" -> "J: a range"
# Mutant: the 6.7.17 tree (src/ at l6718-integ) -> H RED, naming _PARSE_FN_DEF_IMPL (1024 sources) and
# _PARSE_FACTOR_IMPL (898).
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}   # 6.7.16: CYCC= a mutant's cycc, as the other gates take it
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
[ -x "$CC" ] || { echo "SKIP: build/cycc missing"; exit 77; }
T=$(mktemp) && [ -f "$T" ] || { echo "FAIL: jump_target_cap: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
E=$(mktemp) && [ -f "$E" ] || { echo "FAIL: jump_target_cap: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -f "$T" "$E"' EXIT

gen() { # <n-branches>
    echo 'fn main(): i64 {'
    echo '  var x = 0;'
    i=0; while [ "$i" -lt "$1" ]; do echo "  if (x == $i) { x = x + 1; }"; i=$((i + 1)); done
    echo '  return x;'
    echo '}'
}

# >1023 jump targets → must hard-error (non-zero) with the cap message.
gen 1100 > "$T"
if "$CC" < "$T" > /dev/null 2>"$E"; then
    echo "FAIL: a >1023-jump-target function compiled — should hard-error (the jump-target table overflow bug)"; exit 1
fi
grep -q '1023 jump targets' "$E" || { echo "FAIL: overflow gave the wrong error:"; cat "$E"; exit 1; }

# Under the cap → must still compile clean (no false positive).
gen 1000 > "$T"
"$CC" < "$T" > /dev/null 2>&1 || { echo "FAIL: a 1000-branch function (under the cap) failed to compile"; exit 1; }

# 6.7.16 — the cap is a fn's OWN targets. A generic instance is emitted inline in the fn whose call reaches it, and its
# targets were merged into that fn's table: one fn calling 300 distinct generics at f64 (about 5 targets each) was
# refused here although it has no branch of its own. An instance's range is opaque to the enclosing fn now
# (`_jt_merge`, `_jir_in`, src/frontend/parse/fn/generic.cyr) and its targets stay its own; the program must run (300).
# Mutant (2026-10-20, CYCC= its cycc): the 6.3.35 merge back -> RED here ("1023 jump targets"). On every host:
# tests/tcyr/crossos/generic_forward_chain_deep.tcyr (W).
genw() { # <n distinct generics, each called once from main at f64>
    i=0; while [ "$i" -lt "$1" ]; do echo "fn w$i<T>(x: T): i64 { if (sizeof(T) == 8) { return 1; } return 0; }"; i=$((i + 1)); done
    echo 'fn main(): i64 {'
    echo '  var h: f64 = 1.5;'
    echo '  var s = 0;'
    i=0; while [ "$i" -lt "$1" ]; do echo "  s = s + w$i(h);"; i=$((i + 1)); done
    echo '  return s - 250;'
    echo '}'
}
genw 300 > "$T"
"$CC" < "$T" > "$T.bin" 2> "$E" || { echo "FAIL: one fn instantiating 300 generics was refused: $(grep -m1 error "$E")"; rm -f "$T.bin"; exit 1; }
chmod +x "$T.bin"
rc=0; "$T.bin" || rc=$?
rm -f "$T.bin"
[ "$rc" -eq 50 ] || { echo "FAIL: one fn instantiating 300 generics exited $rc, want 50"; exit 1; }

# 6.7.23 — and not its inlined calls'. `#inline` takes a body with `if`s: each call's landings are targets in the caller's
# table, so a fn whose 1,100 calls compiled while the directive was ignored would be refused once it is honoured. The
# entries of replayed bodies are dropped when the table fills (`_jt_evict`), and a replay is an ordinary call where it
# has no room. The struct temps its arguments leave behind count against the 16,384 frame slots as a call's do.
geni() { # <n> <statement using k, a step and s> <declarations>: n copies of the statement in one fn
    echo "$3"
    echo 'fn f(k) {'
    echo '  var s = 0;'
    i=0; while [ "$i" -lt "$1" ]; do echo "  $2" | sed "s/@/$((i % 7))/g"; i=$((i + 1)); done
    echo '  return s;'
    echo '}'
    echo 'var e = f(5);'
    echo 'syscall(60, e % 251);'
}
CLAMP='#inline
fn clamp(x, lo, hi) { if (x < lo) { return lo; } if (x > hi) { return hi; } return x; }'
TEMPS='struct S3 { a; b; c; }
fn mk(v): S3 { var s = S3 { v, 1, 2 }; return s; }
#inline
fn first(p: *S3) { return p.a; }'
inl() { # <label> <want>: the program in $T compiles with its #inline taken, and exits <want>
    "$CC" < "$T" > "$T.bin" 2> "$E" || { echo "FAIL: $1 was refused: $(grep -m1 error "$E")"; rm -f "$T.bin"; exit 1; }
    if grep -q '#inline ignored' "$E"; then echo "FAIL: $1: the helper was not taken: $(grep -m1 '#inline' "$E")"; rm -f "$T.bin"; exit 1; fi
    chmod +x "$T.bin"
    rc=0; "$T.bin" || rc=$?
    rm -f "$T.bin"
    [ "$rc" -eq "$2" ] || { echo "FAIL: $1 exited $rc, want $2"; exit 1; }
}
geni 1100 's = s + clamp(k + @, 2, 8);' "$CLAMP" > "$T"
inl "one fn calling an #inline clamp 1,100 times" 74
geni 900 'if (k == @ + 9) { s = s + 1; } s = s + clamp(k + @, 2, 8);' "$CLAMP" > "$T"
inl "900 branches of a fn's own among 900 #inline clamps" 151
geni 5000 's = s + first(mk(k + @));' "$TEMPS" > "$T"
inl "5,000 struct temps passed to an #inline fn" 86
# A table switch is 5 targets, so the cap used to hold a fn to 204 of them, under the 256 the switch-table records have
# room for. Inlined ones are not held by it: past 256 the compactor must leave the fn alone, and the values stay right.
PICK='#inline
fn pick(k) { switch (k) { case 0: return 3; case 1: return 5; case 2: return 7; case 3: return 11; case 4: return 13; case 5: return 17; default: return 1; } }'
geni 300 's = s + pick((k + @) % 8);' "$PICK" > "$T"
inl "300 #inline table switches in one fn" 167

# 6.7.18 — H: cycc's OWN fns keep headroom under the three per-fn x86 tables: the jump targets (the cap above, a hard
# error past it), the jump sources and the NOP runs (past either, the fn's NOP compaction is skipped — correct code,
# unoptimised). At the 6.7.18 open _PARSE_FN_DEF_IMPL had SATURATED its jump sources (1024 of 1024: cycc skipped its
# compaction) and _PARSE_FACTOR_IMPL used 898; their arms are their own fns now. A probe copy of the tree's compiler
# prints each fn's three counts where the compaction reads them, compiles src/main.cyr, and every fn must stay under
# 3/4 of each cap. The caps are read from the source that enforces them. RED on the 6.7.17 tree (the two fns above).
HCAP_T=$(grep -oE 'if \(jtc < [0-9]+\)' "$ROOT/src/backend/x86/jump.cyr" | head -1 | grep -oE '[0-9]+' || true)
HCAP_S=$(grep -oE '_jsn < [0-9]+ &&' "$ROOT/src/frontend/parse/fn/def.cyr" | head -1 | grep -oE '[0-9]+' || true)
HCAP_N=$(grep -oE '_nrn < [0-9]+ &&' "$ROOT/src/frontend/parse/fn/def.cyr" | head -1 | grep -oE '[0-9]+' || true)
[ -n "$HCAP_T" ] && [ -n "$HCAP_S" ] && [ -n "$HCAP_N" ] || { echo "FAIL: H: a per-fn cap could not be read (jump targets [$HCAP_T], sources [$HCAP_S], NOP runs [$HCAP_N])"; exit 1; }
H=$(mktemp -d) && [ -d "$H" ] || { echo "FAIL: jump_target_cap H: mktemp -d failed"; exit 1; }
trap 'rm -f "$T" "$E"; rm -rf "$H"' EXIT
cp -R "$ROOT/src" "$ROOT/lib" "$H/"
HF="$H/src/frontend/parse/fn/def.cyr"
HA='                var _swn = L64(S + 0x1AC800);'
[ "$(grep -cxF "$HA" "$HF")" -eq 1 ] || { echo "FAIL: H: the compaction's read of the switch-table count is not one line of src/frontend/parse/fn/def.cyr — the probe has no anchor"; exit 1; }
awk -v a="$HA" '{ print } $0 == a { print "                PRSTR(\"fs: \"); PRSTR(S + 0xEC00000 + L64(_fnt_names + fi * 8)); PRSTR(\" \"); PRNUM(L64(S + 0x19E000)); PRSTR(\" \"); PRNUM(_jsn); PRSTR(\" \"); PRNUM(_nrn); PRSTR(\"\\n\");" }' "$HF" > "$HF.p" && mv "$HF.p" "$HF"
(cd "$H" && "$CC" < src/main.cyr > probe 2> probe.err) && [ -s "$H/probe" ] || { echo "FAIL: H: the probe compiler did not build: $(grep -m1 error "$H/probe.err")"; exit 1; }
chmod +x "$H/probe"
# (6.8.8: the plain build of it, for an optimized one does not ask the compaction)
(cd "$H" && CYRIUS_RELEASE=0 ./probe < src/main.cyr > /dev/null 2> fs.txt) || { echo "FAIL: H: the probe did not compile src/main.cyr"; exit 1; }
HR=$(awk -v ct="$HCAP_T" -v cs="$HCAP_S" -v cn="$HCAP_N" '
  $1 == "fs:" { n++; if ($2 == "_PARSE_FN_DEF_IMPL") seen = 1
    if ($3 > mt) { mt = $3; ft = $2 }  if ($4 > ms) { ms = $4; fs = $2 }  if ($5 > mn) { mn = $5; fn = $2 }
    if ($3 * 4 >= ct * 3 || $4 * 4 >= cs * 3 || $5 * 4 >= cn * 3) bad = bad sprintf(" %s (targets %d, sources %d, NOP runs %d)", $2, $3, $4, $5) }
  END { printf "%d|%d|%s|%s %d (%s), sources %d (%s), NOP runs %d (%s)\n", n, seen, bad, "targets", mt, ft, ms, fs, mn, fn }' "$H/fs.txt")
HN=${HR%%|*}; HR=${HR#*|}; HS=${HR%%|*}; HR=${HR#*|}; HB=${HR%%|*}; HM=${HR#*|}
[ "$HN" -ge 4000 ] && [ "$HS" -eq 1 ] || { echo "FAIL: H: the probe reported $HN fns (want >= 4000, _PARSE_FN_DEF_IMPL among them: $HS) — the anchor no longer runs for every fn"; exit 1; }
[ -z "$HB" ] || { echo "FAIL: H: cycc fns at 3/4 or more of a per-fn x86 table (caps: $HCAP_T targets, $HCAP_S sources, $HCAP_N NOP runs):$HB"; exit 1; }
echo "  ok   H: $HN fns of cycc's own source, each under 3/4 of the per-fn x86 tables — the most: $HM"

# 6.8.5 — J: the ranges, kept in order, against a walk of them all. The program mixes what makes them: slice subscripts,
# replays with a subscript in an argument or in the body, and generic instances, whose ranges are recorded before those of
# the code in front of them. A replay that the table fills up in comes to lie round the subscripts dropped inside it. `at <m> <d>` is a push with <m> ranges behind it and <d> inside it.
JF="$H/src/frontend/parse/fn/generic.cyr"
[ "$(grep -cxF 'fn _jir_push(s, e): i64 {' "$JF")" -eq 1 ] && [ "$(grep -cxF 'fn _jir_in(off): i64 {' "$JF")" -eq 1 ] \
    && [ "$(grep -cxF 'fn _jt_evict(S): i64 {' "$ROOT/src/backend/x86/jump.cyr")" -eq 1 ] \
    || { echo "FAIL: J: _jir_push / _jir_in / _jt_evict are not one line each of parse/fn/generic.cyr and x86/jump.cyr — the probe has no anchor"; exit 1; }
cp "$ROOT/src/frontend/parse/fn/def.cyr" "$HF"
sed 's/^fn _jir_push(s, e): i64 {$/fn _jir_push_t(s, e): i64 {/; s/^fn _jir_in(off): i64 {$/fn _jir_in_t(off): i64 {/' "$JF" > "$JF.p" && mv "$JF.p" "$JF"
sed 's/^fn _jt_evict(S): i64 {$/fn _jt_evict_t(S): i64 {/' "$ROOT/src/backend/x86/jump.cyr" > "$H/src/backend/x86/jump.cyr"
cat >> "$JF" <<'EOF'
fn _jt_evict(S): i64 {   # of the table's entries, _jie_t are in the ranges to drop
    var n = L64(S + 0x19E000);
    var c = 0;
    var i = 0;
    while (i < n) {
        var k = _jie_lo;
        var y = 0;
        while (k < vec_len(_jie_v)) {
            if (L64(S + 0x19E008 + i * 8) >= vec_get(_jie_v, k)) { if (L64(S + 0x19E008 + i * 8) <= vec_get(_jie_v, k + 1)) { y = 1; } }
            k = k + 3;
        }
        c = c + y;
        i = i + 1;
    }
    if (c != _jie_t) { _jw_said("held", c - _jie_t); }
    return _jt_evict_t(S);
}
fn _jw_said(m, off): i64 { PRSTR("jw: "); PRSTR(m); PRSTR(" "); PRNUM(off); PRSTR("\n"); return 0; }
fn _jw_walk(v, n, off): i64 {
    var i = 0;
    while (i < n) { if (off >= load64(v + i * 16)) { if (off < load64(v + i * 16 + 8)) { return 1; } } i = i + 1; }
    return 0;
}
fn _jir_in(off): i64 {
    var a = _jir_in_t(off);
    if (a != _jw_walk(_jir_v + _jir_lo * 16, _jir_n - _jir_lo, off)) { _jw_said("asked", off); }
    return a;
}
fn _jir_push(s, e): i64 {
    var n = _jir_n - _jir_lo;
    var b = alloc(n * 16 + 32);
    var m = 0;
    var d = 0;
    var i = 0;
    while (i < n) {
        var x = load64(_jir_v + (_jir_lo + i) * 16);
        var y = load64(_jir_v + (_jir_lo + i) * 16 + 8);
        store64(b + i * 16, x);
        store64(b + i * 16 + 8, y);
        if (x >= s) { if (y <= e) { d = d + 1; } else { m = m + 1; } }
        i = i + 1;
    }
    store64(b + n * 16, s);
    store64(b + n * 16 + 8, e);
    _jir_push_t(s, e);
    if (_jir_n - _jir_lo != n + 1 - d) { _jw_said("count", s); }
    i = 0;
    while (i <= n) {
        var p = load64(b + i * 16);
        var q = load64(b + i * 16 + 8);
        if (_jir_in_t(p) == 0 || _jir_in_t(q - 1) == 0) { _jw_said("lost", p); }
        if (_jir_in_t(q) != _jw_walk(b, n + 1, q)) { _jw_said("end", q); }
        i = i + 1;
    }
    PRSTR("at "); PRNUM(m); PRSTR(" "); PRNUM(d); PRSTR("\n");
    return 0;
}
EOF
(cd "$H" && "$CC" < src/main.cyr > jprobe 2> jprobe.err) && [ -s "$H/jprobe" ] || { echo "FAIL: J: the probe compiler did not build: $(grep -m1 error "$H/jprobe.err")"; exit 1; }
chmod +x "$H/jprobe"
JW=0   # what the program sums up
{
    echo 'include "lib/slice.cyr"'
    echo "$CLAMP"
    printf '#inline\nfn pk(p, i) { var s: [i64] = 0; slice_set(&s, p, 8); return s[i & 7] + s[(i + 1) & 7] + s[(i + 2) & 7]; }\n'
    printf '#inline\nfn z() { if (0 == 1) { return 1; } return 2; }\n'   # its end is a landing, and the next one's start
    i=0; while [ "$i" -lt 12 ]; do echo "fn w$i<T>(x: T, p: *i64): i64 { var s: [i64] = 0; slice_set(&s, p, 8); if (sizeof(T) == 8) { return s[$((i % 8))]; } return 0; }"; i=$((i + 1)); done
    echo 'fn f(k) {'
    echo '  var a: i64[8]; for (var i = 0; i < 8; i += 1) { a[i] = i; }'
    echo '  var s: [i64] = 0; slice_set(&s, &a, 8); var h: f64 = 1.5; var t = 0;'
    i=0; while [ "$i" -lt 1200 ]; do
        case $((i % 100)) in
            50) echo "  t = t + w$((i / 100))(h, &a);"; v=$((i / 100 % 8)) ;;
            *7) echo "  z(); z();"; v=0 ;;
            *5) echo "  t = t + clamp(s[$((i % 8))], s[1], s[6]);"; v=$((i % 8)); [ "$v" -ne 0 ] || v=1; [ "$v" -ne 7 ] || v=6 ;;
            *) echo "  t = t + s[(k + $i) & 7];"; v=$(((5 + i) % 8)) ;;
        esac
        JW=$((JW + v))
        i=$((i + 1)); done
    i=0; while [ "$i" -lt 900 ]; do   # one subscript of its own to five replays, so the table fills at another place each time
        echo "  t = t + pk(&a, k + $i);"; JW=$((JW + (5 + i) % 8 + (6 + i) % 8 + (7 + i) % 8))
        if [ $((i % 5)) -eq 4 ]; then echo "  t = t + s[1];"; JW=$((JW + 1)); fi
        i=$((i + 1)); done
    echo '  return t; }'
    echo 'var e = f(5); syscall(60, e % 251);'
} > "$T"
for m in CYRIUS_DCE=0 CYRIUS_RELEASE=1; do
    (cd "$H" && env "$m" ./jprobe < "$T" > jout 2> jw.txt) || { echo "FAIL: J: the probe did not compile the program ($m): $(grep -m1 error "$H/jw.txt")"; exit 1; }
    JB=$(grep -c '^jw: ' "$H/jw.txt" || true)
    [ "$JB" -eq 0 ] || { echo "FAIL: J: a range of dropped jump targets is lost, answers for code that is not in it, or is miscounted ($m): $JB times, first $(grep -m1 '^jw: ' "$H/jw.txt")"; exit 1; }
    JN=$(awk '$1 == "at" { n++; if ($2 > 0) f++; if ($3 > 0) g++ } END { print n + 0, f + 0, g + 0 }' "$H/jw.txt")
    set -- $JN
    [ "$1" -ge 1000 ] && [ "$2" -ge 100 ] && [ "$3" -ge 1 ] || { echo "FAIL: J: $1 ranges recorded, $2 of them in front of another, $3 round others — the program no longer makes them"; exit 1; }
    chmod +x "$H/jout"
    rc=0; "$H/jout" || rc=$?
    [ "$rc" -eq $((JW % 251)) ] || { echo "FAIL: J: the program exited $rc, want $((JW % 251)) ($m)"; exit 1; }
    echo "  ok   J ($m): $1 ranges of dropped jump targets, $2 recorded in front of another, $3 round others that were dropped before them: each question is answered as a walk of them all answers it"
done

echo "PASS: >1023 jump targets hard-errors, 1000 compiles (the jump-target table overflow bug); 300 generic instances inside one fn are not its targets (6.7.16); nor are 1,100 inlined calls, and 5,000 struct temps passed to an #inline fn fit the frame (6.7.23); every fn of cycc's own source stays under 3/4 of the per-fn x86 tables (6.7.18)"
