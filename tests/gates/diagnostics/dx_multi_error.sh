#!/bin/sh
# v6.4.62 (DX multi-error): assert cycc reports MULTIPLE errors per compile (panic-mode
# recovery) instead of fail-fast, emits NO output on error, exits non-zero, and never
# crashes/hangs on malformed input. Guards the _panic/_sync_skip mechanism, the
# _had_error output gate (EMITELF x2 + cx) + per-fork exit, and the PEEKT anti-hang
# watchdog. (Robustness vs byte-mutated input is the VR-02 parser-fuzz gate's job.)
# mutant: method_of_a_scalar_field src/frontend/parse/decl/field.cyr _fld_tail_bad "    var tail = " => "    if (n2 == 10 || n2 == 19) { return 0; }\n    var tail = " -> "F15"
# mutant: step_reads_any_token src/frontend/parse/ctrl.cyr _for_step_replay "if (_for_step_noname(S) == 1) { return 0; }" => "" -> "BN11"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
. "$ROOT/tests/gates/drivers.inc"
cd "$ROOT" || { echo "FAIL: dx_multi_error: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: build/cycc missing"; exit 77; }
T=$(mktemp) && [ -f "$T" ] || { echo "FAIL: dx_multi_error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
E=$(mktemp) && [ -f "$E" ] || { echo "FAIL: dx_multi_error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
O=$(mktemp) && [ -f "$O" ] || { echo "FAIL: dx_multi_error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -f "$T" "$E" "$O" "$O.got"' EXIT

# 1) TWO reachable functions, each a missing-semicolon (ERR_EXPECT) → BOTH reported,
#    no output, exit non-zero. (main calls them so they aren't DCE-skipped.)
printf 'fn f(): i64 {\n    var p = 1\n    return p;\n}\nfn g(): i64 {\n    var q = 2\n    return q;\n}\nfn main(): i64 { return f() + g(); }\n' > "$T"
rc=0; "$CC" < "$T" > "$O" 2>"$E" || rc=$?
[ "$rc" -ne 0 ] || { echo "FAIL: errored compile exited 0"; exit 1; }
n=$(grep -c '^error:' "$E" || true)
[ "$n" -ge 2 ] || { echo "FAIL: multi-error reported $n errors, want >=2:"; cat "$E"; exit 1; }
[ ! -s "$O" ] || { echo "FAIL: errored compile emitted $(wc -c < "$O") bytes of output (should be 0)"; exit 1; }
grep -q ':3:5: ' "$E" || { echo "FAIL: first error not at :3:5::"; cat "$E"; exit 1; }
grep -q ':7:5: ' "$E" || { echo "FAIL: second error not at :7:5::"; cat "$E"; exit 1; }

# 2) garbage tokens past EOF → must terminate (not SIGSEGV, not hang), no output.
#    ⚠ 6.6.10: the fixture was `var x = @@@ ][ }} return`, and it only exercised the
#    PARSER because the lexer silently dropped a stray `@` (the dropped-at-sign lexer bug). With `@` refused at
#    the lexer, `@@@` exits before one token reaches the parser and the case would pass
#    without testing recovery at all — so the `@@@` is gone, and the last row proves the
#    diagnostic comes from the parser, not the lexer. CHANGELOG [6.6.10]
printf 'fn main(): i64 { var x = ][ }} return' > "$T"
rc=0; timeout 10 "$CC" < "$T" > "$O" 2>"$E" || rc=$?
[ "$rc" -ne 124 ] || { echo "FAIL: garbage input HUNG (timeout)"; exit 1; }
[ "$rc" -ne 139 ] || { echo "FAIL: garbage input SIGSEGV'd (139)"; exit 1; }
[ "$rc" -ne 0 ] || { echo "FAIL: garbage input compiled clean (exit 0)"; exit 1; }
[ ! -s "$O" ] || { echo "FAIL: garbage input emitted output"; exit 1; }
grep -q 'unexpected character' "$E" && { echo "FAIL: garbage input stopped in the LEXER — case 2 no longer reaches parser recovery:"; cat "$E"; exit 1; }

# 2b) v6.4.78 — TRUNCATED input must not spew. `TOKTYP` is an unchecked L64, so past
#     GTCNT it returned zeroed heap = token type 0, never 12 (EOF). Every `t == 12`
#     EOF test in _sync_skip and the block loops therefore failed silently, recovery
#     could never terminate normally, and PARSE_STMT's forced-progress guard was
#     disarmed too (it only advances while GTI < GTCNT). Result: **166,670** stderr
#     lines before the v6.4.62 watchdog aborted. Case 2 above did NOT catch this —
#     its garbage happens to end in a way that recovers — so the shape that matters
#     is input ending MID-CONSTRUCT. Fixed by clamping PEEKT to EOF past GTCNT,
#     inside the existing `_had_error` guard (zero hot-path cost).
#     Bound is generous (200) so it fails on a 166K regression, not on message churn.
#     (issues/archived/2026-07-24-truncated-input-166k-line-error-cascade.md)
for _trunc in 'include "lib/syscalls.cyr"\nvar x = f64_sqrt' \
              'include "lib/syscalls.cyr"\nfn f() { var a = iv_add;\n' \
              'include "lib/syscalls.cyr"\nvar y = 1 +' \
              'include "lib/syscalls.cyr"\nvar z = f64_to(1'; do
    printf '%b' "$_trunc" > "$T"
    rc=0; timeout 30 "$CC" < "$T" > "$O" 2>"$E" || rc=$?
    [ "$rc" -ne 124 ] || { echo "FAIL: truncated input HUNG: $_trunc"; exit 1; }
    [ "$rc" -ne 139 ] || { echo "FAIL: truncated input SIGSEGV'd: $_trunc"; exit 1; }
    _n=$(wc -l < "$E")
    [ "$_n" -le 200 ] || { echo "FAIL: truncated input produced $_n stderr lines (want <=200) for: $_trunc"; head -3 "$E"; exit 1; }
    grep -q 'recovery aborted' "$E" && { echo "FAIL: watchdog fired on truncated input — the desync spin is back: $_trunc"; exit 1; }
    [ ! -s "$O" ] || { echo "FAIL: truncated input emitted output"; exit 1; }
done

# 2c) v6.6.4 — a diagnostic that is followed by MORE EMISSION must not crash the
#     compiler: a capturing closure without lib/alloc.cyr reported correctly and then
#     fell through to `ECALLFIX(S, -1)`, a SIGSEGV on the cx fork after a correct
#     error line (x86 happened to survive the same -1). Run through the cx compiler
#     built from the working tree, since that is where it faulted.
CX=$(mktemp) && [ -f "$CX" ] || { echo "FAIL: dx_multi_error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -f "$T" "$E" "$O" "$O.got" "$CX"' EXIT
cat "$ROOT/src/main_cx.cyr" | "$CC" > "$CX" 2>/dev/null && chmod +x "$CX" || { echo "FAIL: could not build the cx fork"; exit 1; }
printf 'fn main(): i64 { var k = 3; var f = |x| x + k; return callptr(f, 1); }\nvar r = main();\nsyscall(60, r);\n' > "$T"
for _cc in "$CC" "$CX"; do
    rc=0; timeout 30 "$_cc" < "$T" > "$O" 2>"$E" || rc=$?
    [ "$rc" -ne 139 ] || { echo "FAIL: closure-without-alloc SIGSEGV'd after its diagnostic ($_cc)"; exit 1; }
    [ "$rc" -ne 0 ] || { echo "FAIL: closure-without-alloc compiled clean ($_cc)"; exit 1; }
    grep -q 'a capturing closure needs include' "$E" || { echo "FAIL: closure-without-alloc lost its diagnostic ($_cc)"; cat "$E"; exit 1; }
    [ ! -s "$O" ] || { echo "FAIL: closure-without-alloc emitted output ($_cc)"; exit 1; }
done

# 2d) 6.6.10 — a bare `#deprecated` must not clear a panic latch it did not set. An
#     earlier, unresynced error (the struct field) already held the latch, so ERR_MSG
#     swallowed the directive's own error — and the unconditional `_panic = 0` after it
#     un-suppressed the struct error's cascade: 2 errors ('expected identifier', then
#     "unexpected ')'") for one mistake. 6.7.16: the struct's refusal ends at its own `}` now (pass 1's and pass 2's
#     declaration steps), so the directive is no longer under it and reports its own mistakes — row D1 below, which
#     wants exactly the three. (The guard itself stays: it is right wherever a latch does reach a directive.)

# 2e) 6.7.14 — one mistake, one error (issues/archived/2026-10-08-diagnostic-cascades-and-locationless-eof-errors.md).
#     Each case prints EXACTLY the errors listed — `cascade <label> <want error count> <file> <head>...`
#     names every `error:` head it must print (after `error:<source>:`), and any other `error:`
#     or `warning:` line is a cascade. Before 6.7.14:
#     K1 a const fn's unknown name: the definition check's "unknown name 't' in a const context",
#        then the run-time compile of the same body's "undefined variable 't'" one column on (K2
#        `nosuch`, K3 `t = 1;`). K4 control: a second, different unknown name `u` is still reported.
#     K5-K10 an unclosed call: the `)` miss stepped the `;`, the statement's `;` check stepped
#        the `for` / `while`, and the resync re-entered inside its header ("expected '=', got
#        '<'", "return outside a fn body"); `g(1;` added "'g' expects 2 arguments, got 1"; an
#        unclosed `syscall(39, 0;` added "syscall arity mismatch".
#     K11 a method-call for step: the step went on to compile `inc()` as a FREE call, so the
#        end of the compile added "undefined function 'inc'" twice and "refusing to emit binary";
#        the one error now carries a note naming the rule. K12 a free-call step `f()`: it added a
#        false "undefined variable 'f'"; one error and the note. K13 control: a bare-name step `i`
#        is one error with no note (no call).
#     RED on 87ef0dd9 (the lane before this bite): K1-K12 (K4 printed the duplicate 't' too).
kfail=0
cascade() {
    _cl=$1; _cw=$2; _cf=$3; shift 3
    printf '%b' "$_cf" > "$T"
    rc=0; timeout 30 env ${KENV:-} "${KCC:-$CC}" < "$T" > "$O" 2>"$E" || rc=$?
    [ "$rc" -eq 1 ] || { echo "FAIL: $_cl: rc $rc, want 1"; cat "$E"; kfail=$((kfail + 1)); return 0; }
    _cn=$(grep -c '^error' "$E" || true)
    _wn=$(grep -c '^warning' "$E" || true)
    if [ "$_cn" -ne "$_cw" ] || [ "$_wn" -ne 0 ]; then
        echo "FAIL: $_cl: $_cn error(s) + $_wn warning(s), want $_cw + 0:"; grep '^error\|^warning' "$E"
        kfail=$((kfail + 1)); return 0
    fi
    for _ch in "$@"; do
        grep -qF "error:<source>:$_ch" "$E" || { echo "FAIL: $_cl: no 'error:<source>:$_ch':"; grep '^error' "$E"; kfail=$((kfail + 1)); return 0; }
    done
    return 0
}
KF='fn main() { return 0; }\nvar r = main();\n'
cascade K1 1 'const fn f(n) {\n    if (n > 0) { var t = 1; }\n    return t;\n}\n'"$KF" "3:12: unknown name 't' in a const context"
cascade K2 1 'const fn f(n) {\n    return n + nosuch;\n}\n'"$KF" "2:16: unknown name 'nosuch' in a const context"
cascade K3 1 'const fn f(n) {\n    t = 1;\n    return 0;\n}\n'"$KF" "2:5: 't' is not a local of this const fn"
cascade K4 2 'const fn f(n) {\n    return n + t + u;\n}\n'"$KF" "2:16: unknown name 't' in a const context" "2:20: undefined variable 'u'"
KG='fn g(a, b) { return a + b; }\nfn main() {\n    var x = 0;\n'
KL='    for (var i = 0; i < 3; i = i + 1) { x = x + 1; }\n    return x;\n}\nvar r = main();\n'
KW='    while (x < 3) { x = x + 1; }\n    return x;\n}\nvar r = main();\n'
cascade K5 1 "$KG"'    g(1, 2;\n'"$KL" "4:11: expected ')', got ';'"
cascade K6 1 "$KG"'    g(1, 2;\n'"$KW" "4:11: expected ')', got ';'"
cascade K7 1 "$KG"'    var y = g(1, 2;\n'"$KW" "4:19: expected ')', got ';'"
cascade K8 1 "$KG"'    g(1;\n'"$KL" "4:8: expected ')', got ';'"
cascade K9 1 "$KG"'    var y = syscall(39, 0;\n'"$KL" "4:26: expected ')', got ';'"
cascade K10 1 "$KG"'    syscall(39, 0;\n'"$KL" "4:18: expected ')', got ';'"
cascade K11 1 'struct C { n; }\nimpl C { fn inc(self) { self.n = self.n + 1; return 0; } }\nfn main() {\n    var c = C { 0 };\n    for (var i = 0; c.n < 3; c.inc()) { i = i + 1; }\n    return c.n;\n}\nvar r = main();\n' "5:31: expected '=', got '.'"
grep -q "note: a for step is an assignment" "$E" || { echo "FAIL: K11: the note naming the rule is missing"; kfail=$((kfail + 1)); }
grep -q "undefined function\|refusing to emit" "$E" && { echo "FAIL: K11: the step's call reached the undefined-function check"; kfail=$((kfail + 1)); }
KS='fn f(): i64 { return 0; }\nfn go(): i64 {\n    var i = 0;\n'
cascade K12 1 "$KS"'    for (i = 0; i < 3; f()) { i = i + 1; }\n    return i;\n}\nvar r = go();\n' "4:25: expected '=', got '('"
grep -q "note: a for step is an assignment" "$E" || { echo "FAIL: K12: the note naming the rule is missing"; kfail=$((kfail + 1)); }
cascade K13 1 "$KS"'    for (i = 0; i < 3; i) { i = i + 1; }\n    return i;\n}\nvar r = go();\n' "4:25: expected '=', got ')'"
grep -q "note: a for step" "$E" && { echo "FAIL: K13: a bare-name step got the call note"; kfail=$((kfail + 1)); }
# K14-K16 (6.7.14, found beside the const-field fix) — a `.field` / `.m(..)` on a name declared nowhere is
#     "undefined variable 't'" once: its `sid == 0` arm added "no struct type in scope for 't'; ...
#     (missing include?)" for the same base. The next statement still reports its own (K15's `u`).
#     RED on 90883a62: K14-K16.
KU='struct P { x; }\nfn main() {\n'
cascade K14 1 "$KU"'    t.x = 1;\n    return 0;\n}\nvar r = main();\n' "3:5: undefined variable 't'"
cascade K15 2 "$KU"'    t.x += 1;\n    var v = u.x;\n    return v;\n}\nvar r = main();\n' "3:5: undefined variable 't'" "4:13: undefined variable 'u'"
cascade K16 1 "$KU"'    t.m(1);\n    return 0;\n}\nvar r = main();\n' "3:5: undefined variable 't'"
# KT (6.7.17, the review of genb) a list ending `,)` — a call's `h(1,)` is "unexpected ')'" and a definition's `fn h(a,)`
#    "expected identifier, got ')'"; the arity check then counted the empty entry: "'h' expects 1 argument, got 2" at
#    the call, "'h' expects 2 arguments, got 1" at each call of the definition. It stands down there (`_ar_trail`, as
#    for an unclosed list, K8). KT1 a call, KT2 a method call, KT3 the definition; KT4 control: another call's real
#    arity error is still reported. RED on the review branch before the fix (9c7f1e370): KT1-KT4 (the extra line).
cascade KT1 1 'fn h(a) { return a; }\nfn main() {\n    var y = h(1,);\n    return y;\n}\nvar r = main();\n' "3:17: unexpected ')'"
cascade KT2 1 'struct P { x; }\nimpl P { fn m(self, a) { return a; } }\nfn main() {\n    var p = P { 1 };\n    return p.m(1,);\n}\nvar r = main();\n' "5:18: unexpected ')'"
cascade KT3 1 'fn h(a,) { return 3; }\nfn main() {\n    return h(1) + h(1, 2);\n}\nvar r = main();\n' "1:8: expected identifier, got ')'"
cascade KT4 2 'fn h(a) { return a; }\nfn k() { return h(1, 2); }\nfn main() {\n    var y = h(1,);\n    return y + k();\n}\nvar r = main();\n' "2: 'h' expects 1 argument, got 2" "4:17: unexpected ')'"
# Z1-Z8 (6.7.16, issues/archived/2026-10-18-zone-replay-reports-only-first-latched-error.md) — THE DECLARATION ZONE REPORTS ONE ERROR
#     PER DECLARATION, as a fn's statements do. EMIT_GVAR_INITS replayed its entries without releasing the panic latch,
#     so the first latched error swallowed every later entry's: Z1 (the filed repro, verbatim) printed only 2:13, Z2 one
#     "unknown struct field", Z3 one "expected ','", Z4 (a destructure's zone check between two others) one, Z8 (a bad
#     declaration between good ones) one. Controls: Z5 one bad declaration is one error; Z6 the pair after a first
#     statement (PARSE_VAR: a statement each, two before too); Z7 a vector-call pair (its refusal latches nothing: two
#     before too). RED with the latch clear reverted (6.7.16's 7965f3685 as CYCC): Z1-Z4 Z8.
ZG='fn g(): i64 { return 1; }\n'
ZP='struct P { a; b; }\n'
cascade Z1 2 "$ZG"'var p = g(1 2);\nvar q = g(3 4);\nsyscall(60, 0);\n' "2:13: expected ')', got number 2" "3:13: expected ')', got number 4"
cascade Z2 2 "$ZP"'var p = P { c: 1, b: 2 };\nvar q = P { d: 1, b: 2 };\nsyscall(60, 0);\n' "2:16: unknown struct field in initializer" "3:16: unknown struct field in initializer"
cascade Z3 2 "$ZP"'var p = P { 3 4 };\nvar q = P { 5 6 };\nsyscall(60, 0);\n' "2:15: expected ',' between struct literal elements" "3:15: expected ',' between struct literal elements"
cascade Z4 3 "$ZG"'fn h(): i64 { return 1; }\nvar p = g(1 2);\nvar a, b = h();\nvar q = g(3 4);\nsyscall(60, 0);\n' "3:13: expected ')', got number 2" "4:12: multi-value destructure binds 2 names, but 'h' returns 1 value" "5:13: expected ')', got number 4"
cascade Z5 1 "$ZG"'var p = g(1 2);\nvar q = 5;\nsyscall(60, q);\n' "2:13: expected ')', got number 2"
cascade Z6 2 "$ZG"'syscall(39);\nvar p = g(1 2);\nvar q = g(3 4);\nsyscall(60, 0);\n' "3:13: expected ')', got number 2" "4:13: expected ')', got number 4"
cascade Z7 2 'fn mkv(a, b): f64v2 { var v: f64v2; store64(&v, a); store64(&v + 8, b); return v; }\nstruct S { k; }\nimpl S { fn mv(self): f64v2 { return mkv(41, 7); } }\nvar s: S = S { 1 };\nvar w = mkv(41, 7);\nvar v = s.mv();\nsyscall(60, 0);\n' "5:9: 'mkv' returns a vector by value" "6:9: 'mv' returns a vector by value"
cascade Z8 2 "$ZG"'var a = 1;\nvar p = g(1 2);\nvar b = 2;\nvar q = g(3 4);\nvar c = 3;\nsyscall(60, a + b + c);\n' "3:13: expected ')', got number 2" "5:13: expected ')', got number 4"
# D1-D5 (6.7.16, met with issues/archived/2026-10-19-pass-one-enum-member-refusal-swallows-later-declaration-errors.md) — A `)` /
#     `]` THAT CLOSES NOTHING at the top level did not stop pass 1's walk of the statements after the first one
#     (`_prescan_skip_stmt`): its depth went negative, a later fn body's `;` ended the "statement" and the walk met that
#     fn's `}` as "unmatched '}' at module scope" — which stops the compile, so the real error was never printed. D1 the
#     2d source (the struct's refusal released at its `}`): its three mistakes; D2 `#deprecated ) )` alone (was the
#     invented "unmatched '}'" alone); D3 / D4 a stray `)` / `]` before a fn; D5 control: an extra `)` inside a
#     statement keeps its one error. RED on 9af62f08a (the lane before the bite): D1-D4 ("unmatched '}'").
cascade D1 3 'struct Q { a; b: ; }\n#deprecated ) )\nfn f(): i64 { return 1; }\nsyscall(60, f());\n' "1:18: expected identifier, got ';'" "2:1: #deprecated needs a message string" "2:13: unexpected ')'"
cascade D2 2 '#deprecated ) )\nfn f(): i64 { return 1; }\nsyscall(60, f());\n' "1:1: #deprecated needs a message string" "1:13: unexpected ')'"
cascade D3 1 ') fn f(): i64 { return 1; }\nsyscall(60, f());\n' "1:1: unexpected ')'"
cascade D4 1 '] fn f(): i64 { return 1; }\nsyscall(60, f());\n' "1:1: unexpected ']'"
cascade D5 1 'syscall(60, 0));\nfn f(): i64 { if (1) { return 2; } return 1; }\nsyscall(60, f());\n' "1:15: expected ';', got ')'"
grep -q "unmatched '}'" "$E" && { echo "FAIL: D5: an invented unmatched '}'"; kfail=$((kfail + 1)); }
# D6-D11 (6.7.16, met with the same issue) — A REFUSED SIGNATURE OVER AN EMPTY BODY: `fn h(5) { }`, `impl 5 { }`, a method
#     `fn a(5) { }`. A body's statement resync is what released the signature's latch, so with no statement it held past
#     the `}` and the next fn's first statement (D6, D8), the next method's (D9), a directive (D7) or the program's first
#     statement (D10) lost its error. PARSE_FN_DEF and pass 2's impl step (`_tl_impl2`) release it at the body's `}`
#     (`_tl_decl_end`). D11 control: a body with a statement was already right. RED on 746548d92 (the lane before the
#     bite): D6-D10; PARSE_FN_DEF without its release: D6 D7 D9 D10; `_tl_impl2` without: D8.
cascade D6 2 'fn h(5) { }\nfn g(): i64 { var x = 1 2; return x; }\nsyscall(60, g());\n' "1:6: expected identifier, got number 5" "2:25: expected ';', got number 2"
cascade D7 3 'fn h(5) { }\n#deprecated ) )\nfn f(): i64 { return 1; }\nsyscall(60, f());\n' "1:6: expected identifier, got number 5" "2:1: #deprecated needs a message string" "2:13: unexpected ')'"
cascade D8 2 'impl 5 { }\nfn g(): i64 { var x = 1 2; return x; }\nsyscall(60, g());\n' "1:6: expected identifier, got number 5" "2:25: expected ';', got number 2"
cascade D9 2 'struct S { a; }\nimpl S {\n    fn a(5) { }\n    fn b(self): i64 { var x = 1 2; return x; }\n}\nsyscall(60, 0);\n' "3:10: expected identifier, got number 5" "4:33: expected ';', got number 2"
cascade D10 2 'fn h(5) { }\nvar a = 1;\na = 2;\nsyscall(60, 1 2);\n' "1:6: expected identifier, got number 5" "4:15: expected ')', got number 2"
cascade D11 2 'fn h(5): i64 { return 0; }\nfn g(): i64 { var x = 1 2; return x; }\nsyscall(60, g());\n' "1:6: expected identifier, got number 5" "2:25: expected ';', got number 2"
# Z9-Z13 (6.7.16, issues/archived/2026-10-20-zone-replay-last-entry-latch-swallows-first-statement-error.md) — THE ZONE'S LAST
#     ENTRY'S LATCH NO LONGER SWALLOWS THE FIRST STATEMENT'S ERROR. EMIT_GVAR_INITS ends with the latch as it found it
#     (pass 2's silent re-read of a refused declaration), so an entry's latch is released before PARSE_PROG while the
#     re-read's keeps PARSE_PROG from reporting that declaration twice. Z9 (the filed repro, verbatim) printed 2:13 and
#     4:12 only; Z10 / Z11 (const_checked.sh M1 and enum_member_separator.sh S8 behind a zone entry) and Z12 (a
#     destructure as the last entry) stay one error each / the first statement's own; Z13 the repro in a `kernel;` build
#     (CYRIUS_ELF64_KERNEL=1: the replay runs after PARSE_PROG). Each on the x86_64, aarch64, cx and PE compilers built
#     from this tree (one front end). RED with the restore reverted: Z9 on every leg. Clearing the latch outright at the
#     replay's end (5d2c35caf, reverted): Z10 / Z11 two errors.
A64C=$(mktemp) && [ -f "$A64C" ] || { echo "FAIL: dx_multi_error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
PEC=$(mktemp) && [ -f "$PEC" ] || { echo "FAIL: dx_multi_error: mktemp failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -f "$T" "$E" "$O" "$O.got" "$CX" "$A64C" "$PEC"' EXIT
cat "$ROOT/src/main_aarch64.cyr" | "$CC" > "$A64C" 2>/dev/null && chmod +x "$A64C" || { echo "FAIL: could not build the aarch64 fork"; exit 1; }
cat "$ROOT/src/main_win.cyr" | "$CC" > "$PEC" 2>/dev/null && chmod +x "$PEC" || { echo "FAIL: could not build the PE fork"; exit 1; }
# cascade_legs <label> <want> <file> <head>... — `cascade` on each leg.
cascade_legs() {
    _zl=$1; _zw=$2; _zf=$3; shift 3
    for _lg in x86 a64 cx pe; do
        case $_lg in x86) KCC=$CC ;; a64) KCC=$A64C ;; cx) KCC=$CX ;; pe) KCC=$PEC ;; esac
        cascade "$_zl $_lg" "$_zw" "$_zf" "$@"
    done
    KCC=
}
cascade_legs Z9 3 "$ZG"'var p = g(1 2);\nsyscall(60 0);\nsyscall(60 1);\n' "2:13: expected ')', got number 2" "3:12: expected ')', got number 0" "4:12: expected ')', got number 1"
cascade_legs Z10 1 'var a = 1;\nconst X;\nsyscall(60, 1);\n' "2:8: expected '=', got ';'"
cascade_legs Z11 1 'var a = 1;\nenum E { A 5 }\nsyscall(60, E.A);\n' "2:12: expected identifier, got number 5"
cascade_legs Z12 3 'fn h(): i64 { return 1; }\nvar a = 1;\nvar c, b = h();\nsyscall(60 0);\nsyscall(60 1);\n' "3:12: multi-value destructure binds 2 names, but 'h' returns 1 value" "4:12: expected ')', got number 0" "5:12: expected ')', got number 1"
KENV=CYRIUS_ELF64_KERNEL=1
cascade Z13 3 'kernel;\n'"$ZG"'var p = g(1 2);\nsyscall(60 0);\nsyscall(60 1);\n' "3:13: expected ')', got number 2" "4:12: expected ')', got number 0" "5:12: expected ')', got number 1"
KENV=
# ZO1-ZO13 (6.7.17, issues/archived/2026-10-20-zone-replay-error-printed-after-later-pass-one-refusal.md) — THE PARSE'S DIAGNOSTICS PRINT
#     IN SOURCE ORDER. The parse is several walks — pass 1 refuses a declaration as it registers it, pass 2 parses the fn
#     bodies, the declaration zone's initializers are parsed by the replay after both (a `kernel;` build's after the
#     program) — and each printed as it went: `var p = g(1 2);` then `const X;` printed 3:8 before 2:13. The parse now
#     HOLDS its diagnostics and prints them sorted by their head's token (a stable sort; util.cyr `_eb_end`). `ordered`
#     names every `error` / `warning` / note / hint line in the order it must print. ZO1 the filed repro verbatim; ZO2 a
#     pass-2 fn body after a zone entry's error; ZO3 an annotation refusal between two zone errors; ZO4 a `kernel;`
#     build's statements and fn against the replay after them (CYRIUS_ELF64_KERNEL=1, as Z13); ZO5 a record's note moves
#     with it (K12's for step after a zone error); ZO6 a warning rides too (pass 2's typed-pointer warning after a zone
#     error); ZO7 CYRIUS_DIAG_UNBUFFERED=1 prints the old order (ZO1's source: 3:8 first); ZO8 an exit mid-parse writes
#     what is held first (pass 1's struct-layout warning, then the unmatched `}` that stops the compile: `_die`); ZO9 a
#     compiler FAULT mid-parse (a 64 KiB stack, calls nested 1000 deep) writes what is held and dies of the fault (rc
#     139; `_eb_fault`, Linux). Each on the x86_64, aarch64, cx and PE compilers built from this tree.
#     RED on e3d59ddc1 (before the holding): ZO1-ZO6 on every leg (the old order). `_die` without its `_eb_end`: ZO8
#     (the warning lost). `_eb_arm` returning at once: ZO9 (nothing printed). `_eb_begin` ignoring the switch: ZO7.
ordered() {
    _ol=$1; _ow=$2; _of=$3; shift 3
    printf '%b' "$_of" > "$T"
    rc=0; timeout 30 env ${KENV:-} "${KCC:-$CC}" < "$T" > "$O" 2>"$E" || rc=$?
    [ "$rc" -eq "$_ow" ] || { echo "FAIL: $_ol: rc $rc, want $_ow"; cat "$E"; kfail=$((kfail + 1)); return 0; }
    grep -E '^(error|warning)|^  (note|hint)' "$E" > "$O.got" || true
    _on=$(wc -l < "$O.got")
    [ "$_on" -eq "$#" ] || { echo "FAIL: $_ol: $_on line(s), want $#:"; cat "$O.got"; kfail=$((kfail + 1)); return 0; }
    _oi=0
    for _oh in "$@"; do
        _oi=$((_oi + 1))
        sed -n "${_oi}p" "$O.got" | grep -qF -- "$_oh" || { echo "FAIL: $_ol: line $_oi is not '$_oh':"; cat "$O.got"; kfail=$((kfail + 1)); return 0; }
    done
    return 0
}
ordered_legs() {
    _zl=$1; shift
    for _lg in x86 a64 cx pe; do
        case $_lg in x86) KCC=$CC ;; a64) KCC=$A64C ;; cx) KCC=$CX ;; pe) KCC=$PEC ;; esac
        ordered "$_zl $_lg" "$@"
    done
    KCC=
}
ZR='fn g(): i64 { return 1; }\nvar p = g(1 2);\nconst X;\nvar q = 3;\nsyscall(60, 0);\n'
UV="undefined variable"
ordered_legs ZO1 1 "$ZR" "error:<source>:2:13: expected ')', got number 2" "error:<source>:3:8: expected '=', got ';'"
ordered_legs ZO2 1 'var g = 1;\nvar h = zz;\nfn f(): i64 { return zz1; }\nsyscall(60, 0);\n' "error:<source>:2:9: $UV 'zz'" "error:<source>:3:22: $UV 'zz1'"
ordered_legs ZO3 1 'var p = zz;\nvar q: Nope = 3;\nvar r = zz2;\nsyscall(60, 0);\n' "error:<source>:1:9: $UV 'zz'" "error:<source>:2:8: unknown type 'Nope' for variable 'q'" "  note: a type is i8..i64" "error:<source>:3:9: $UV 'zz2'"
KENV=CYRIUS_ELF64_KERNEL=1
ordered ZO4 1 'kernel;\nvar p = zz;\nvar q = 1;\nq = zz3;\nfn f(): i64 { return zz4; }\n' "error:<source>:2:9: $UV 'zz'" "error:<source>:4:5: $UV 'zz3'" "error:<source>:5:22: $UV 'zz4'"
KENV=
ordered_legs ZO5 1 "$ZG"'var p = g(1 2);\nfn go(): i64 {\n    var i = 0;\n    for (i = 0; i < 3; g()) { i = i + 1; }\n    return i;\n}\nsyscall(60, go());\n' "error:<source>:2:13: expected ')', got number 2" "error:<source>:5:25: expected '=', got '('" "  note: a for step is an assignment"
ordered_legs ZO6 1 'var p = zz;\nfn f(): i64 { var q = 5; var r: *i64 = q; return 0; }\nsyscall(60, f());\n' "error:<source>:1:9: $UV 'zz'" "warning:<source>:2:41: assigning non-pointer to typed pointer"
KENV=CYRIUS_DIAG_UNBUFFERED=1
ordered_legs ZO7 1 "$ZR" "error:<source>:3:8: expected '=', got ';'" "error:<source>:2:13: expected ')', got number 2"
KENV=
ordered_legs ZO8 1 'struct A { x; }\nstruct A { y; }\n}\n' "warning:<source>:2:8: struct 'A' redefined with a different layout" "error:<source>:3:1: unmatched '}' at module scope" "  hint: if it was meant to close a fn or block"
ZD=$(awk 'BEGIN { s = ""; for (i = 0; i < 1000; i++) s = s "f("; printf "%s1", s; for (i = 0; i < 1000; i++) printf ")" }')   # 6.8.8: bare parens fit
for _lg in x86 a64 cx pe; do
    case $_lg in x86) KCC=$CC ;; a64) KCC=$A64C ;; cx) KCC=$CX ;; pe) KCC=$PEC ;; esac
    printf 'const X;\nfn f(x): i64 { return %s; }\nsyscall(60, f(1));\n' "$ZD" > "$T"
    rc=0; ( ulimit -s 64; ulimit -c 0; timeout 30 "$KCC" < "$T" > "$O" 2>"$E" ) 2> /dev/null || rc=$?
    if [ "$rc" -ne 139 ]; then echo "FAIL: ZO9 $_lg: rc $rc, want 139 (the compiler's fault on a 64 KiB stack)"; head -3 "$E"; kfail=$((kfail + 1))
    elif ! grep -q "^error:<source>:1:8: expected '=', got ';'" "$E"; then echo "FAIL: ZO9 $_lg: the held error was lost at the fault:"; cat "$E"; kfail=$((kfail + 1)); fi
done
KCC=
# ZO10 — a vec abort mid-parse (an index out of range: a compiler bug) runs lib/vec.cyr's `_vec_die_hook` first, which the
#     parse window sets to the writer of what it holds (util.cyr `_eb_begin`): the hook's output, then the abort's line,
#     rc 1. The compiler's own abort has no input that reaches it, so the row runs the hook in a program and checks the
#     window sets it. RED: `_vec_abort` not calling the hook (the "held" line missing); `_eb_begin` not setting it.
printf 'include "lib/vec.cyr"\nfn hk(): i64 { syscall(1, 2, "held\\n", 5); return 0; }\nvar v = vec_new();\nvec_push(v, 7);\n_vec_die_hook = &hk;\nvar x = vec_get(v, 3);\nsyscall(60, 0);\n' > "$T"
rc=0; "$CC" < "$T" > "$O" 2>"$E" || rc=$?
if [ "$rc" -ne 0 ]; then echo "FAIL: ZO10: the hook program did not compile:"; cat "$E"; kfail=$((kfail + 1))
else
    chmod +x "$O"; rc=0; "$O" > /dev/null 2>"$E" || rc=$?
    if [ "$rc" -ne 1 ] || [ "$(tr '\n' '|' < "$E")" != "held|vec: index out of bounds|" ]; then
        echo "FAIL: ZO10: a vec abort: rc $rc, stderr '$(tr '\n' '|' < "$E")' (want rc 1, the hook's line, then the abort's)"; kfail=$((kfail + 1))
    fi
fi
grep -q '^    _vec_die_hook = &_eb_end;' "$ROOT/src/common/util.cyr" || { echo "FAIL: ZO10: the parse window no longer sets lib/vec.cyr's abort hook"; kfail=$((kfail + 1)); }
# ZO11-ZO12 (6.7.17 review) — THE PARSE WINDOW ENDS WHERE THE FORK'S PARSE ENDS, not only at the end of file. The window
#     closed only when the top-level PARSE_PROG stopped AT the end of file (`_dl_pw_end`); one that recovery left at a
#     module-scope `}` kept it open past the parse, into FIXUP, which writes raw and exits raw: every held error was LOST
#     (`if (1 {`: stderr was "note:  unreachable fns (" + the refusal, its count held too), and the cx fork printed its
#     undefined-function header before them. Each fork now ends the window after its last parse (`_eb_end`). ZO11 that
#     program on every leg, now its two errors in source order (the header fix below, KH1-KH6, took away the `}` that
#     stopped the top level: no recovery shape that reaches FIXUP with the window open is known now, so ZO12 is the
#     guard); ZO12 each fork's driver ends the window between its last parse and what follows it. RED before the fix:
#     ZO11 on every leg (stderr: the FIXUP lines alone), ZO12 on every fork.
ZW='var p = zz;\nfn f(): i64 { if (1 { return 0; } return 1; }\nfn main(): i64 { return f(); }\nvar r = main();\n'
ordered_legs ZO11 1 "$ZW" "error:<source>:1:9: $UV 'zz'" "error:<source>:2:21: expected ')', got '{'"
KCC=
for _fk in $(drivers); do
    awk '/^ *(PARSE_PROG|EMIT_GVAR_INITS)\(S\);/ { p = NR } /^ *_eb_end\(\);/ { if (p) e = NR }
         /^(FIXUP\(S\);|if \(_cx_mode_refused)/ { if (!f) f = NR }
         END { exit !(p && e > p && f > e) }' "$ROOT/src/$_fk.cyr" ||
        { echo "FAIL: ZO12: src/$_fk.cyr does not end the parse window (_eb_end) between its last parse and FIXUP"; kfail=$((kfail + 1)); }
done
# ZO13 (6.7.17 review) — A DIAGNOSTIC'S `error:` GOES THROUGH THE WRITER THAT HOLDS IT. D111's struct-value refusal
#     (parse/deref_store.cyr `_ssc_err`) wrote its `error:` raw: printed at once while the rest of its line was held, its record opened
#     by the line's tail and never keyed (FM_LOOKUP ran before it), so it sorted FIRST — a fn body's 4:55 before the zone's
#     3:9. RED before the fix (and diagnostic_writer_census.sh).
ordered_legs ZO13 1 'struct Q { a; b; }\nfn take(x: i64): i64 { return x; }\nvar p = zz;\nfn f(): i64 { var q: Q; q.a = 1; q.b = 2; return take(q); }\nvar r = f();\nsyscall(60, r);\n' "error:<source>:3:9: $UV 'zz'" "error:<source>:4:55: a struct value cannot be passed to an integer parameter - 'q' is the struct 'Q'"
# KH1-KH6 (6.7.17 review, met) — A BLOCK HEAD'S MISSING `)` IS ONE ERROR. The `)` check stepped one token whatever it
#     was, so `if (x {` stepped the block's `{`: its `}` closed the enclosing fn, then "return outside a fn body", every
#     later fn unparsed ("undefined function 'main'", "refusing to emit binary"). A `{` there is the block's now
#     (parse/ctrl.cyr `_hdr_rparen`). KH1 `if`, KH2 `elif`, KH3 `while`, KH4 `switch`, KH5 an if expression; KH6 the
#     statement after the block still reports its own. RED before the fix: KH1-KH6 (2-3 errors and the warning).
KM='}\nfn main(): i64 { return f(1); }\nvar r = main();\n'
KP="expected ')', got '{'"
cascade_legs KH1 1 'fn f(x): i64 {\n    if (x { return 0; }\n    return 1;\n'"$KM" "2:11: $KP"
cascade_legs KH2 1 'fn f(x): i64 {\n    if (x == 1) { return 0; } elif (x == 2 { return 1; }\n    return 2;\n'"$KM" "2:44: $KP"
cascade_legs KH3 1 'fn f(x): i64 {\n    while (x < 3 { x = x + 1; }\n    return x;\n'"$KM" "2:18: $KP"
cascade_legs KH4 1 'fn f(x): i64 {\n    switch (x { case 1: return 0; }\n    return 1;\n'"$KM" "2:15: $KP"
cascade_legs KH5 1 'fn f(x): i64 {\n    var y = if (x { 1 } else { 2 };\n    return y;\n'"$KM" "2:19: $KP"
cascade_legs KH6 2 'fn f(x): i64 {\n    if (x { return 0; }\n    return QQ;\n'"$KM" "2:11: $KP" "3:12: $UV 'QQ'"
# G1-G2 (6.7.16, met beside issues/archived/2026-10-20-wide-struct-if-expression-branch-refusal-cascades-at-variable-use.md) —
#     AN UNINITIALIZED VECTOR GLOBAL IN THE ZONE IS ONE ERROR. G1 `var V: f64v2;` was two errors at 1:13: pass 1's
#     "vector global 'V' takes no initializer but 0" (for no initializer at all) and the replay's "uninitialized
#     variable not allowed"; pass 1 now judges only an initializer that is there. G2 (control) a vector global
#     initialised to 5 keeps its own refusal. RED on the lane before this bite: G1 (2 errors).
GU="uninitialized variable not allowed; use \`var X = 0;\` or initial value"
cascade_legs G1 1 'var V: f64v2;\nsyscall(60, 0);\n' "1:13: $GU"
cascade_legs G2 1 'var V: f64v2 = 5;\nsyscall(60, 0);\n' "1:14: vector global 'V' takes no initializer but 0"
# L1-L14 (6.7.16, issues/archived/2026-10-20-literal-of-undeclared-struct-name-cascades-expected-semicolon.md) — A STRUCT LITERAL
#     WHOSE NAME IS NOTHING (no struct, variable or fn) IS ONE ERROR, AT THE NAME. `var x = Q { 1 };` was "undefined
#     variable 'Q'" and then "expected ';', got '{'"; in a fn the resync stopped inside the braces ("unexpected ';'",
#     "unexpected '}'", "return outside a fn body"). Where the literal stands whole in a value place — a declaration's
#     initializer (any balanced wrap), an assignment, `return`, an argument — the name is reported once as before, the
#     `{ .. }` stepped, and a declared variable marked so `x.a` stands down (`_slit_undecl`; the zone sweep's `_gu_slit0`
#     for a fn body compiled before the replay). L1 the top-level repro verbatim (2:11 and 3:11); L2 the fn repro verbatim
#     — 3:15, and line 4's `var y = P { 2 };` (P has two fields) keeps its OWN refusal, a positional literal short of a
#     field (4:19, "missing struct field in initializer" since 6.7.16; "unexpected '}'" before); L3 after the first statement; L4 wrapped, `Q<i64> { .. }`, named elements, `x.a = 2`, `x.m()`; L5 an
#     assignment, L6 `return`, L7 an argument; L8 the zone global read in a fn body before the replay; L9 an annotation
#     naming Q (`var x: Q = Q { 1 };`: the annotation's one error). Controls: L10 `match nn { .. }` (nn nothing) keeps
#     "undefined variable 'nn'" and parses its body; L11 `var x = 5;` then `x.a` keeps its own error; L12 a declared
#     struct's literal compiles. L13 --syntax-only (a sibling file's struct): no error — it was a false "expected ';',
#     got '{'". RED on the lane before this bite: L1-L9 (L2: five errors), L13.
SQ="undefined variable 'Q' (missing include or enum?)"
cascade_legs L1 2 'struct P { a; }\nvar x = Q { 1 };\nvar y = R { 2 };\nsyscall(60, 0);\n' "2:9: $SQ" "3:9: undefined variable 'R'"
cascade_legs L2 2 'struct P { a; b; }\nfn f(): i64 {\n    var x = Q { 1 };\n    var y = P { 2 };\n    return 0;\n}\nsyscall(60, f());\n' "3:13: $SQ" "4:19: missing struct field in initializer"
cascade_legs L3 1 'var z = 1;\nz = 2;\nvar x = Q { 1 };\nsyscall(60, x.a);\n' "3:9: $SQ"
cascade_legs L4 1 'fn f(): i64 {\n    var x = (Q<i64> { a: 1, b: 2 });\n    x.a = 2;\n    x.m();\n    return x.a;\n}\nsyscall(60, f());\n' "2:14: $SQ"
cascade_legs L5 1 'fn f(): i64 { var x = 0; x = Q { 1 }; return x; }\nsyscall(60, f());\n' "1:30: $SQ"
cascade_legs L6 1 'fn f(): i64 { return Q { 1 }; }\nsyscall(60, f());\n' "1:22: $SQ"
cascade_legs L7 1 'fn g(a, b): i64 { return a; }\nfn f(): i64 { return g(Q { 1 }, 2); }\nsyscall(60, f());\n' "2:24: $SQ"
cascade_legs L8 1 'var x = Q { 1 };\nfn f(): i64 { return x.a; }\nsyscall(60, f() + x.a);\n' "1:9: $SQ"
cascade_legs L9 1 'fn f(): i64 { var x: Q = Q { 1 }; return x.a; }\nsyscall(60, f());\n' "1:22: unknown type 'Q' for variable 'x'"
cascade_legs L10 1 'fn f(): i64 {\n    match nn { 5 => { return 1; } _ => { return 2; } }\n    return 0;\n}\nsyscall(60, f());\n' "2:11: undefined variable 'nn'"
cascade_legs L11 1 'var x = 5;\nfn f(): i64 { return x.a; }\nsyscall(60, f());\n' "2:25: no struct type in scope for 'x'"
printf 'struct Q { a; }\nfn f(): i64 { var x = Q { 41 }; return x.a + 1; }\nsyscall(60, f());\n' > "$T"
rc=0; "$CC" < "$T" > "$O" 2>"$E" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$O" ]; then echo "FAIL: L12: a declared struct's literal did not compile:"; cat "$E"; kfail=$((kfail + 1))
else chmod +x "$O"; rc=0; "$O" || rc=$?; [ "$rc" -eq 42 ] || { echo "FAIL: L12: exit $rc, want 42"; kfail=$((kfail + 1)); }; fi
for _sl in 'var x = Q { 1 };\nsyscall(60, x.a);\n' 'fn f(): i64 { var x = Q { 1 }; return x.a; }\nsyscall(60, f());\n'; do
    printf '%b' "$_sl" > "$T"
    rc=0; "$CC" --syntax-only < "$T" > "$O" 2>"$E" || rc=$?
    if [ "$rc" -ne 0 ] || grep -q '^error' "$E"; then echo "FAIL: L13: --syntax-only refused a sibling struct's literal ($_sl):"; cat "$E"; kfail=$((kfail + 1)); fi
done
# F1-F14 (6.7.16, met while landing issues/archived/2026-10-20-zone-generic-call-carrying-generic-instance-call-misread.md) — A
#     `.name` PAST A FIELD THAT IS NO STRUCT IS ONE ERROR, IN ITS OWN WORDS, AT THE NAME: "field 'n' is not a struct: it has
#     no field 'b'". `w.n.b` (n an i64) read "expected ';', got '.'" (in a condition "expected ')'"), and `w.n.b = 1;` /
#     `+= 1` added "undefined variable 'b'" to "expected '=', got '.'" (`_fld_tail_bad`, from the read's
#     `_field_load_on` and the store's `_fst_on`). F1 a read, F2 a store, F3 a compound store, F4 F5 one hop down
#     (`w.p.a.b`), F6 an f64 / u8 / bool field (the statement's one error), F7 a condition, F8 F9 a global in the zone and
#     after the first statement, F10 through a `*W` and two names on; F11 a field whose type its declaration refused
#     (F11's refusal is at the type's name, 1:15, since f16's 3482cd42e; s16 wrote it at the token after, 1:20 — the
#     wave-4 integration)
#     (`p: Later`, Later below) stands down: the declaration's one error (it added three); F12 the next name still reports
#     its own. Controls (run): F13 a struct field's chain (`w.p.a`) and a range after a scalar field (`w.n..5`); F14
#     --syntax-only (a sibling file's struct) stays silent. RED on the lane before this bite: F1-F12 x4 legs;
#     `_fld_tail_bad` answering 0: the same; `_fld_rtype_at` answering 0: F11 x4 (3 errors: "field 'p' is not a struct").
FH='struct Pt { a; }\nstruct W { p: Pt; n; f: f64; u: u8; b: bool; }\n'
FNS="is not a struct: it has no field"
cascade_legs F1 1 "$FH"'fn f(): i64 { var w: W; return w.n.b; }\nsyscall(60, f());\n' "3:36: field 'n' $FNS 'b'"
cascade_legs F2 1 "$FH"'fn f(): i64 { var w: W; w.n.b = 1; return 0; }\nsyscall(60, f());\n' "3:29: field 'n' $FNS 'b'"
cascade_legs F3 1 "$FH"'fn f(): i64 { var w: W; w.n.b += 1; return 0; }\nsyscall(60, f());\n' "3:29: field 'n' $FNS 'b'"
cascade_legs F4 1 "$FH"'fn f(): i64 { var w: W; return w.p.a.b; }\nsyscall(60, f());\n' "3:38: field 'a' $FNS 'b'"
cascade_legs F5 1 "$FH"'fn f(): i64 { var w: W; w.p.a.b = 2; return 0; }\nsyscall(60, f());\n' "3:31: field 'a' $FNS 'b'"
cascade_legs F6 1 "$FH"'fn f(): i64 { var w: W; return w.f.x + w.u.y + w.b.z; }\nsyscall(60, f());\n' "3:36: field 'f' $FNS 'x'"
cascade_legs F7 1 "$FH"'fn f(): i64 { var w: W; if (w.n.b == 1) { return 1; } return 0; }\nsyscall(60, f());\n' "3:33: field 'n' $FNS 'b'"
cascade_legs F8 1 'struct V { n; }\nvar GV = V { 4 };\nsyscall(60, GV.n.q);\n' "3:18: field 'n' $FNS 'q'"
cascade_legs F9 1 'struct V { n; }\nvar z = 1;\nz = 2;\nvar GV = V { 4 };\nsyscall(60, GV.n.q);\n' "5:18: field 'n' $FNS 'q'"
cascade_legs F10 1 "$FH"'fn f(pw: *W): i64 { return pw.n.b.c; }\nsyscall(60, 0);\n' "3:33: field 'n' $FNS 'b'"
cascade_legs F11 1 'struct W { p: Later; }\nstruct Later { a; }\nfn f(): i64 { var w: W; w.p.a = 33; return w.p.a; }\nsyscall(60, f());\n' "1:15: struct field type 'Later' is declared after its use"
cascade_legs F12 2 "$FH"'fn f(): i64 { var w: W; var t = w.n.b; return u; }\nsyscall(60, f());\n' "3:37: field 'n' $FNS 'b'" "3:47: undefined variable 'u'"
# 6.8.5: a method of such a field, plain or with a type list, in the same words (it was "expected ';', got '.'"), and a field
# with a `<` behind it (the same, or "expected ')'").
FNM="is not a struct: it has no method"
cascade_legs F15 1 "$FH"'fn f(): i64 { var w: W; return w.n.m(); }\nsyscall(60, f());\n' "3:36: field 'n' $FNM 'm'"
cascade_legs F16 1 "$FH"'fn f(): i64 { var w: W; w.f.m(1).q(2); return 0; }\nsyscall(60, f());\n' "3:29: field 'f' $FNM 'm'"
cascade_legs F17 1 "$FH"'fn f(): i64 { var w: W; return w.p.a.m<i64>(1); }\nsyscall(60, f());\n' "3:38: field 'a' $FNM 'm'"
cascade_legs F18 1 "$FH"'fn f(): i64 { var w: W; if (w.n.b < 3) { return 1; } return 0; }\nsyscall(60, f());\n' "3:33: field 'n' $FNS 'b'"
printf 'struct Pt { a; }\nstruct W { p: Pt; n; }\nfn f(): i64 { var w: W; w.p.a = 30; w.n = 2; var s = 0; for i in w.n..4 { s = s + i; } return w.p.a + s - 2; }\nsyscall(60, f());\n' > "$T"
rc=0; "$CC" < "$T" > "$O" 2>"$E" || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$O" ]; then echo "FAIL: F13: a struct field's chain / a range after a scalar field did not compile:"; cat "$E"; kfail=$((kfail + 1))
else chmod +x "$O"; rc=0; "$O" || rc=$?; [ "$rc" -eq 33 ] || { echo "FAIL: F13: exit $rc, want 33"; kfail=$((kfail + 1)); }; fi
printf 'struct W { p: Other; n; }\nfn f(): i64 { var w: W; return w.p.a.b + w.p.c; }\nvar r = f();\n' > "$T"
rc=0; "$CC" --syntax-only < "$T" > "$O" 2>"$E" || rc=$?
grep -q "is not a struct: it has no field" "$E" && { echo "FAIL: F14: --syntax-only refused a sibling struct's field chain:"; cat "$E"; kfail=$((kfail + 1)); }
# RI1-RI16 (6.7.17, issues/archived/2026-10-21-refused-source-cascades-or-names-the-wrong-error.md, B3) — A REFUSED INITIALIZER THAT
#     DECIDED ITS VARIABLE'S TYPE MARKS THE VARIABLE (`_ini_refd`, by its slot): its `.field` read, store and method call
#     stand down, the initializer's one error standing for them. `var y = QQ; return y.a;` added "no struct type in scope
#     for 'y'", and the zone's `var y = mkw().p;` (refused "needs storage in a fn's frame") the same at `y.a`. RI1 / RI2
#     the filed repros verbatim (the zone, a fn); RI3 after the first statement (a fn reading it and the program); RI4 /
#     RI5 the zone with a fn body compiled before the replay (the sweep's twin, `_gu_ini0`: a struct call the chain goes
#     on from, a name that is nothing); RI6 a store and a method call; RI7 a copy `var z = (y);`; RI8 a field of a refused
#     generic call's argument `idf(QQ)`; RI9 an unknown field in the zone (the twin). Controls — each keeps its own
#     error: RI10 `var y = QQ + 1; y.a` (an operator fixes an integer: two errors); RI11 a same-named `var y = 5;` in
#     another fn; RI12 an inner block's same-named `var y = 5;`; RI13 one whole call of a non-generic `: i64` fn
#     (`foo(QQ)`: its return types y); RI14 the zone's valid `var y = PP.a;` (`y.a` before the replay and after it: two); RI15 `var z =
#     y + 0;` of a marked y. RI16 --syntax-only stays silent. RED with l6717-integ 1578711db's build/cycc as CYCC (the x86 leg;
#     the others build from the tree): RI1-RI9, RI11 / RI12 (three errors). Mutants (x86 leg): `_ini_refd` marking
#     nothing -> RED RI1-RI9 RI11 RI12 (RI4 / RI5 / RI9: the sweep's held reports printed by `_gu_presolve`); `_gu_ini0`
#     marking nothing -> RED RI4 RI5 RI9; `_ini_refd` and `_gu_presolve` both off -> RI5's two held reports are lost
#     (one error printed, none for `y.a` / `y.b`): the net is what keeps a twin the replay disagrees with from hiding one.
RIW='struct P { a; b; }\nstruct W { p: P; n; }\nfn mkw(): W { var w: W; w.p.a = 1; return w; }\n'
cascade_legs RI1 1 "$RIW"'var y = mkw().p;\nsyscall(60, y.a);\n' "4:9: 'mkw' returns a struct by value"
cascade_legs RI2 1 'struct Q { a; b; }\nfn f(): i64 { var y = QQ; return y.a; }\nsyscall(60, f());\n' "2:23: undefined variable 'QQ'"
cascade_legs RI3 1 'struct Q { a; b; }\nvar z = 0;\nz = 1;\nvar y = QQ;\nfn f(): i64 { return y.a; }\nsyscall(60, f() + y.b);\n' "4:9: undefined variable 'QQ'"
cascade_legs RI4 1 "$RIW"'var y = mkw().p;\nfn g(): i64 { return y.a; }\nsyscall(60, g() + y.b);\n' "4:9: 'mkw' returns a struct by value"
cascade_legs RI5 1 'struct Q { a; b; }\nvar y = (QQ);\nfn g(): i64 { y.a = 3; return y.b; }\nsyscall(60, g());\n' "2:10: undefined variable 'QQ'"
cascade_legs RI6 1 'struct Q { a; b; }\nfn f(): i64 { var y = QQ.b; y.a = 1; y.m(); return y.b; }\nsyscall(60, f());\n' "2:23: undefined variable 'QQ'"
cascade_legs RI7 1 'struct Q { a; b; }\nfn f(): i64 { var y = QQ; var z = (y); return z.a; }\nsyscall(60, f());\n' "2:23: undefined variable 'QQ'"
cascade_legs RI8 1 'struct Q { a; b; }\nfn idf<T>(v: T): T { return v; }\nfn f(): i64 { var y = idf(QQ); return y.a; }\nsyscall(60, f());\n' "3:27: undefined variable 'QQ'"
cascade_legs RI9 1 'struct Q { a; b; }\nvar PP = Q { 1, 2 };\nvar y = PP.zz;\nfn g(): i64 { return y.a; }\nsyscall(60, g());\n' "3:14: unknown field 'zz' on struct 'Q'"
cascade_legs RI10 2 'struct Q { a; b; }\nfn f(): i64 { var y = QQ + 1; return y.a; }\nsyscall(60, f());\n' "2:23: undefined variable 'QQ'" "2:41: no struct type in scope for 'y'"
cascade_legs RI11 2 'struct Q { a; b; }\nfn f(): i64 { var y = QQ; return y.a; }\nfn g(): i64 { var y = 5; return y.a; }\nsyscall(60, f() + g());\n' "2:23: undefined variable 'QQ'" "3:36: no struct type in scope for 'y'"
cascade_legs RI12 2 'struct Q { a; b; }\nfn f(): i64 { var y = QQ; if (1 == 1) { var y = 5; return y.a; } return y.a; }\nsyscall(60, f());\n' "2:23: undefined variable 'QQ'" "2:62: no struct type in scope for 'y'"
cascade_legs RI13 2 'struct Q { a; b; }\nfn foo(x): i64 { return x; }\nfn f(): i64 { var y = foo(QQ); return y.a; }\nsyscall(60, f());\n' "3:27: undefined variable 'QQ'" "3:42: no struct type in scope for 'y'"
cascade_legs RI14 2 'struct Q { a; b; }\nvar PP = Q { 1, 2 };\nvar y = PP.a;\nfn g(): i64 { return y.a; }\nsyscall(60, g() + y.b);\n' "4:25: no struct type in scope for 'y'" "5:22: no struct type in scope for 'y'"
cascade_legs RI15 2 'struct Q { a; b; }\nfn f(): i64 { var y = QQ; var z = y + 0; return z.a; }\nsyscall(60, f());\n' "2:23: undefined variable 'QQ'" "2:52: no struct type in scope for 'z'"
printf 'fn f(): i64 { var y = QQ; return y.a; }\nvar y2 = QQ2;\nfn g(): i64 { return y2.a; }\nvar r = f() + g();\n' > "$T"
rc=0; "$CC" --syntax-only < "$T" > "$O" 2>"$E" || rc=$?
if [ "$rc" -ne 0 ] || grep -q '^error' "$E"; then echo "FAIL: RI16: --syntax-only refused a sibling file's names:"; cat "$E"; kfail=$((kfail + 1)); fi
# BN1-BN10 (6.7.22) — A NUMBER WHERE A NAME IS DUE IS ITS ERROR, NEVER A CRASH. After "expected identifier, got number
#     170000000" the declaration's head read the token's value as a name, an offset into the name pool: past the pool's end
#     the compiler died of SIGSEGV (rc 139) with the error printed, on every target's compiler. BN1 a field with no `;`
#     before the next token; BN2 in a field's place; BN3 a field's type; BN4 a union's; BN5 a struct's name (the struct it
#     would have named is unknown after it); BN6 a fn's; BN7 a local's; BN8 a global's; BN9 a literal's field; BN10 the
#     control, a number inside the pool. RED with CYCC= the compiler before the fix (bfb1aedc9): BN1-BN9's x86 leg, rc 139
#     (the other legs' compilers are built from this tree; that commit's own died of BN1, BN5 and BN9 alike).
BU='fn f(): i64 { var b: B; b.z = 1; return b.z; }\n'
cascade_legs BN1 1 'struct B { a: i64 170000000; z: i64; }\n'"$BU" "1:19: expected identifier, got number 170000000"
cascade_legs BN2 1 'struct B { 170000000; z: i64; }\n'"$BU" "1:12: expected identifier, got number 170000000"
cascade_legs BN3 1 'struct B { a: 170000000; z; }\n'"$BU" "1:15: expected identifier, got number 170000000"
cascade_legs BN4 1 'union B { a: i64 170000000; z: i64; }\n'"$BU" "1:18: expected identifier, got number 170000000"
cascade_legs BN5 2 'struct 170000000 { a; }\nfn f(): i64 { var b: B; return 0; }\n' "1:8: expected identifier, got number 170000000" "2:22: unknown type 'B' for variable 'b'"
cascade_legs BN6 1 'fn 170000000(): i64 { return 1; }\nfn f(): i64 { return f(); }\n' "1:4: expected identifier, got number 170000000"
cascade_legs BN7 1 'fn f(): i64 { var 170000000 = 5; var z = 1; return z; }\n' "1:19: expected identifier, got number 170000000"
cascade_legs BN8 1 'var 170000000 = 5;\nvar z = 1;\nfn f(): i64 { return z; }\n' "1:5: expected identifier, got number 170000000"
cascade_legs BN9 1 'struct B { a; z; }\nfn f(): i64 { var b = B { a: 1, 170000000: 2 }; return b.z; }\n' "2:33: expected identifier, got number 170000000"
cascade_legs BN10 1 'struct B { a: i64 5; z: i64; }\n'"$BU" "1:19: expected identifier, got number 5"
# BN11-BN18 (6.7.22) — a classic-for step reads its first token as a name with no "expected" before it. BN11-BN14 a number
#     past the pool's end, rc 139 on every leg through this lane's c7354e17a; BN15 one inside it (it was "undefined variable
#     'in'"); BN16 a float, BN17 a string; BN18 the control, a builtin's call keeps "expected '='".
bnf() {   # <row> <step> <message>
    cascade_legs "$1" 1 'fn f(): i64 { var p: i64[2]; for (var i = 0; i < 3; '"$2"') { i += 1; } return 0; }\n' "1:$3"
}
bnf BN11 '170000000 += 1' '53: expected identifier, got number 170000000'
bnf BN12 '170000000 = 1' '53: expected identifier, got number 170000000'
bnf BN13 '170000000.x = 1' '53: expected identifier, got number 170000000'
bnf BN14 '170000000[0] = 1' '53: expected identifier, got number 170000000'
bnf BN15 '5 += 1' '53: expected identifier, got number 5'
bnf BN16 '1.5 += 1' '53: expected identifier, got float literal'
bnf BN17 '"abc" = 1' '53: expected identifier, got string'
bnf BN18 'store64(&p, 1)' "60: expected '=', got '('"
grep -q 'note: a for step is an assignment' "$E" || { echo "FAIL: BN18: the note about a call is gone"; kfail=$((kfail + 1)); }
[ "$kfail" -eq 0 ] || { echo "FAIL: dx_multi_error: $kfail cascade row(s) red (K1-K16, KT1-KT4, Z1-Z13, ZO1-ZO13, KH1-KH6, G1-G2, L1-L13, F1-F14, D1-D11, RI1-RI16, BN1-BN18)"; exit 1; }

# 3) VALID input still compiles + emits (no false positive).
printf 'fn main(): i64 { return 42; }\n' > "$T"
"$CC" < "$T" > "$O" 2>/dev/null || { echo "FAIL: valid program failed to compile"; exit 1; }
[ -s "$O" ] || { echo "FAIL: valid program emitted no output"; exit 1; }

echo "PASS: dx multi-error — N>=2 errors, no output on error, no crash/hang on garbage, truncated input bounded (<=200 lines, no watchdog), error-then-emit does not fault (x86 + cx), one mistake one error (K1-K16; a list ending \`,)\` KT1-KT4), one error per declaration-zone declaration (Z1-Z8), the zone's last latch released for the first statement on x86_64 / aarch64 / cx / PE and in a kernel build (Z9-Z13), the parse's diagnostics in source order, held through an exit, a fault and a vec abort, ended where the parse ends, every head through the writer (ZO1-ZO13), a block head's missing \`)\` one error (KH1-KH6), an uninitialized vector global in the zone one error (G1-G2), a struct literal whose name is nothing one error at the name (L1-L13), a \`.name\` past a field that is no struct one error in its own words, a method of one too (F1-F18), a stray \`)\` / \`]\` at the top level is its own error (D1-D5), a refused signature over an empty body ends at its \`}\` (D6-D11), a refused initializer that decided its variable's type silences the variable's \`.field\` / method uses, in a fn, the zone (a fn body before the replay too) and after the first statement, by slot (RI1-RI16), valid emits"
exit 0
