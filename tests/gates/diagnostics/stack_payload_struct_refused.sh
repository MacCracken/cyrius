#!/bin/sh
# stack_payload_struct_refused.sh — 6.7.21 (D6, the user's decision, 2026-12-14: "refuse at every size";
# issues/archived/2026-11-08-small-struct-result-payload-read-as-address.md). A STRUCT VALUE IS NO `: stack` VARIANT'S PAYLOAD.
#
# THE DEFECT (measured on 6.7.18 – 6.7.20, x86_64; identically on aarch64 and PE). A `: stack` enum's payload
# constructor (`Ok`, `Err`, `Some`, a program's own) takes its payload in an untyped parameter, which takes a word
# (6.7.13's D5 (a)), so `return Ok(n);` with n a struct compiled with no diagnostic and carried one word: an 8-byte
# `Nuc { z: u32; a: u32 }` its bytes (0x380000001a), a 16 / 24-byte record its FIRST FIELD alone. Binding the payload
# back to a struct (`var n: Nuc = v;`, `var n: Nuc = f()?;`) declares a handle, which reads that word as the record's
# address: the filed repro SIGSEGV'd (exit 139), bhava's 16-byte addendum read another record's fields (222, 222).
# Now refused at the argument, at EVERY size, naming the struct and the two ways to carry it:
#   a struct value cannot be a variant's payload - 'n' is the struct 'Nuc', passed to 'Ok' - carry a pointer to a
#   record that outlives the call, or pack its bytes into an integer
# (src/frontend/parse/deref_store.cyr `_ssc_vpay`: D111's `_dsr_rec` / `_ssv_at` with the size gate off; the
# constructor marked as pass 1 registers it, src/frontend/parse/types/enum.cyr, fn flag 4194304 — every constructor).
#
#   axis 1  the two filed repros VERBATIM: the reporter's file and bhava's sp16 block — exit 1, the message at the
#           `Ok(..)`'s argument (line:col), one error, no binary; on x86_64, aarch64, Mach-O arm64 / x86_64, cx, PE.
#   axis 2  every size (4 / 8 / 16 / 24 B) x every source D106 / D111 name: a local, a by-value parameter, a
#           struct-typed field, a struct-returning call, `*p` of a `*T`; through Ok / Err / Some / a program's own
#           `: stack` variant.
#   axis 3  every spelling: parentheses, a destructure, `?` on the constructor, a global, a closure's capture, a
#           generic's instance (T = S8 / S16), a method's and an operator's result, top level (a global, a field, `*P`,
#           a call), two in one fn (each reported). A named argument (`Ok(v: n)`) is refused by its own rule (a
#           constructor takes no named arguments) — the record never travels. A top-level call over 16 B is its own
#           one refusal (S19).
#   axis 4  ANTI-VACUOUS: what carries a record compiles and runs — `Ok(p)` of a `*T`, a handle, a `Str`, `Ok(n.a)`,
#           `Ok(load64(&n))`, `Ok(&G)`, a `*T` field, a `: *T` call, a call's field, a generic at i64 / `*T`, a nullary
#           variant, and an ORDINARY untyped fn (`ok_via(0, n)`: D5 (a) stays whole for every other fn, D6).
#           tests/tcyr/crossos/stack_payload_struct_carried.tcyr runs the values on every host.
#   axis 5  (met beside D6) A VECTOR VALUE INTO ANY VARIANT CONSTRUCTOR — `: stack` or boxed — is refused as into any
#           untyped parameter (6.7.16's D101, 6.7.17's D24): `_vsc_arg` stood down for a callee with no source
#           definition, which every constructor is, so `Ok(w)`, `Some(mkv())`, `Bv(w)` passed one word in silence. A
#           constructor carries fn flag 4194304 now. `Ok(&w)` and a lane (`Ok(load64(&w))`) compile.
#   axis 6  (6.7.21's a19, the agent default taken at the wave-1 integration, as D6 decides it for `: stack`) A STRUCT
#           VALUE INTO A BOXED VARIANT'S CONSTRUCTOR (`enum B { V(x); }`, no `: stack`; every argument of `B2(x, y)`):
#           the heap record stored one word — an 8-byte record's bytes, a 16 / 24-byte one's first field — and
#           `var p: S16 = load64(b + 8);` read that word as the address (the staged repro: rc 0, exit 139). Refused
#           with D6's words: B0 the repro verbatim, every size x every source, every spelling; BK what carries a record
#           (a handle, a `*T`, a `Str`, packed bytes, a field) compiles and runs; X B0 on every cross leg.
#
# MUTATION LEDGER (2026-12-14; the tree with the one change, its 2-stage cycc, this gate run with CYCC=; M1-M4 measured
# before S19 and axis 5 were rows — they are M5's and M6 / M7's):
#   M1 CYCC= the tree before D6 (600351593)                -> RED 45: R1 R2, every axis-2 row (L/P/F/C/D x 4 sizes),
#                                                            S1-S17, X R1 / R2 / L4 on the macho_x86 and pe legs (the
#                                                            aarch64 / cx compilers are built from the tree); K green
#   M2 `_ssc_vpay` answering 0                             -> RED 54: every refusal row but S18, on every leg
#   M3 `_ssc_big` = `_rcv_big` (the 8-byte gate kept)      -> RED 30: R1, L/P/F/C/D 4 and 8, the 8 B spellings (S1 S3
#                                                            S4 S6 S8 S9 S11 S14 S17), X R1 / L4 on every leg
#   M4 the constructor mark not set (enum.cyr)             -> RED 54: as M2 (then flag 2097152, `: stack` only)
#   M5 `_bx_pcmpe_arg` asking `_ssc_arg` after the         -> RED 1: S19 (two error lines; S19 is green on M1-M4)
#      argument's own refusal (ec63c2194)
#   M6 CYCC= the tree before axis 5 (2304a8249)            -> RED 10: V1-V8, X V1 on the macho_x86 and pe legs
#   M7 the constructor's fn flag 4194304 not set           -> RED 13: V1-V8, X V1 on every leg
#   M8 CYCC= the tree before a19 (fd8006cd1: `_ssc_vpay`   -> RED 36: B0, BL/BP/BF/BC/BD x 4 sizes, BS1-BS12 (BS11b
#      for a `: stack` constructor only)                       too), X B0 on the macho_x86 and pe legs; BK green
#   M9 CYCC= the tree before the if-expression's naming     -> RED 2: S20, BS13 ("'S8' returns the struct 'S8'")
#      (f3793b81c)
#   real tree                                              -> GREEN 128
#
# Exit 77 = could not run (the SKIP protocol): no compiler, or no scratch directory.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: compiler $CC missing"; exit 77; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "SKIP: mktemp -d failed"; exit 77; }
trap 'rm -rf "$D"' EXIT

pass=0; fail=0; nrows=0
MSG="a struct value cannot be a variant's payload"
TAIL="carry a pointer to a record that outlives the call, or pack its bytes into an integer"

# $1 label  $2 expected text (fixed string)  $3 source  [$4 the error-line count, default 1]
refuse() {
    nrows=$((nrows + 1))
    printf '%s' "$3" > "$D/r.cyr"
    rc=0
    "$CC" < "$D/r.cyr" > "$D/r.bin" 2> "$D/r.err" || rc=$?
    nerr=$(grep -c '^error' "$D/r.err" 2> /dev/null || true)
    want=${4:-1}
    if [ "$rc" -ne 1 ]; then
        printf '  FAIL: %-40s rc=%s, want 1 (first line: %s)\n' "$1" "$rc" \
            "$(grep -v '^note' "$D/r.err" | head -1 || true)"; fail=$((fail + 1))
    elif ! grep -qF -- "$2" "$D/r.err"; then
        printf '  FAIL: %-40s no "%s" (got: %s)\n' "$1" "$2" "$(grep '^error' "$D/r.err" | head -1 || true)"
        fail=$((fail + 1))
    elif [ -s "$D/r.bin" ]; then
        printf '  FAIL: %-40s refused but still emitted a binary\n' "$1"; fail=$((fail + 1))
    elif [ "$nerr" != "$want" ]; then
        printf '  FAIL: %-40s %s error lines, want %s\n' "$1" "$nerr" "$want"; grep '^error' "$D/r.err" | head -4
        fail=$((fail + 1))
    else
        pass=$((pass + 1))
    fi
}
# $1 label  $2 source  $3 expected exit (x86_64 only: the cross legs compile, crossos/ runs the values)
accept() {
    nrows=$((nrows + 1))
    printf '%s' "$2" > "$D/a.cyr"
    rc=0
    "$CC" < "$D/a.cyr" > "$D/a.bin" 2> "$D/a.err" || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$D/a.bin" ]; then
        printf '  FAIL: %-40s did not compile (rc=%s: %s)\n' "$1" "$rc" "$(grep '^error' "$D/a.err" | head -1 || true)"
        fail=$((fail + 1)); return 0
    fi
    if grep -q '^error\|^warning' "$D/a.err"; then
        printf '  FAIL: %-40s compiled with a diagnostic: %s\n' "$1" "$(grep '^error\|^warning' "$D/a.err" | head -1)"
        fail=$((fail + 1)); return 0
    fi
    [ -n "${3:-}" ] || { pass=$((pass + 1)); return 0; }
    chmod +x "$D/a.bin"
    r=0; ( ulimit -c 0; timeout 30 "$D/a.bin" ) > /dev/null 2>&1 || r=$?
    if [ "$r" = "$3" ]; then pass=$((pass + 1))
    else printf '  FAIL: %-40s exit %s, want %s\n' "$1" "$r" "$3"; fail=$((fail + 1)); fi
}

# ── axis 1: the two filed repros, verbatim ──
R1F="$ROOT/docs/development/issues/repros/2026-11-08-small-struct-result-payload-read-as-address.cyr"
[ -f "$R1F" ] || R1F="$ROOT/docs/development/issues/archived/repros/2026-11-08-small-struct-result-payload-read-as-address.cyr"
[ -f "$R1F" ] || { echo "FAIL: the filed repro is missing (issues/ and issues/archived/)"; exit 1; }
R1=$(cat "$R1F")
R2='include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/io.cyr"
include "lib/alloc.cyr"
include "lib/result.cyr"
struct Two { a; b; }
var SENT: i64[2];
fn two_new(a, b): Result { var s: Two; s.a = a; s.b = b; return Ok(s); }
fn via_q(a, b): Result { var s: Two = two_new(a, b)?; return Ok(s.b); }
fn main() {
    var t1, v1 = two_new(26, 56);
    fmt_hex(v1); println("");          # 1a: the payload is the first field alone
    SENT[0] = 111; SENT[1] = 222;
    var t2, v2 = two_new(&SENT, 56);
    var b: Two = v2;
    fmt_int(b.b); println("");         # 222, SENT[1]: b reads through the word as an address
    var t3, v3 = via_q(&SENT, 56);
    fmt_int(v3); println("");          # 222 through ? as well
    return 0;
}
var r = main();
sys_exit_group(r);
'
R1W="error:<source>:29:15: $MSG - 'n' is the struct 'Nuc', passed to 'Ok' - $TAIL"
R2W="error:<source>:8:68: $MSG - 's' is the struct 'Two', passed to 'Ok' - $TAIL"
echo "=== axis 1: the filed repros verbatim ==="
refuse "R1 the reporter's repro file" "$R1W" "$R1"
refuse "R2 bhava's sp16 block" "$R2W" "$R2"

# ── axis 2: every size x every source ──
H='include "lib/syscalls.cyr"
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/str.cyr"
include "lib/result.cyr"
include "lib/tagged.cyr"
struct S4 { z: u32; }
struct S8 { z: u32; a: u32; }
struct S16 { a; b; }
struct S24 { a; b; c; }
struct W { k; n4: S4; n8: S8; n16: S16; n24: S24; }
enum My: stack { Nn(); Vv(x); }
'
echo "=== axis 2: 4 / 8 / 16 / 24 B; a local, a parameter, a field, a call, *p; Ok / Err / Some / Vv ==="
for N in 4 8 16 24; do
    refuse "L$N a local into Ok" "$MSG - 'n' is the struct 'S$N', passed to 'Ok' - $TAIL" \
        "$H"'fn f(): Result { var n: S'$N'; return Ok(n); }'
    refuse "P$N a by-value parameter into Err" "$MSG - 'n' is the struct 'S$N', passed to 'Err' - $TAIL" \
        "$H"'fn f(n: S'$N'): Result { return Err(n); }'
    refuse "F$N a struct-typed field into Some" "$MSG - 'w.n$N' is the struct 'S$N', passed to 'Some' - $TAIL" \
        "$H"'fn f(w: *W): Option { return Some(w.n'$N'); }'
    refuse "C$N a struct-returning call into Vv" "$MSG - 'mk' returns the struct 'S$N', passed to 'Vv' - $TAIL" \
        "$H"'fn mk(): S'$N' { var n: S'$N'; return n; }
fn f() { return Vv(mk()); }'
    refuse "D$N *p of a *T into Ok" "$MSG - '*p' is the struct 'S$N', passed to 'Ok' - $TAIL" \
        "$H"'fn f(p: *S'$N'): Result { return Ok(*p); }'
done

# ── axis 3: every spelling ──
echo "=== axis 3: parentheses, a destructure, ?, a global, a closure, a generic, a method, an operator, top level ==="
refuse "S1 Ok((n))" "$MSG - 'n' is the struct 'S8'" "$H"'fn f(): Result { var n: S8; return Ok((n)); }'
refuse "S2 Ok(((n))) at 16 B" "$MSG - 'n' is the struct 'S16'" "$H"'fn f(): Result { var n: S16; return Ok(((n))); }'
refuse "S3 var t, v = Ok(n);" "$MSG - 'n' is the struct 'S8'" "$H"'fn f(): i64 { var n: S8; var t, v = Ok(n); return v; }'
refuse "S4 var x = Ok(n)?;" "$MSG - 'n' is the struct 'S8'" "$H"'fn f(): Result { var n: S8; var x = Ok(n)?; return Ok(x); }'
refuse "S5 a global in a fn" "$MSG - 'G' is the struct 'S24'" "$H"'var G: S24 = S24 { 1, 2, 3 };
fn f(): Result { return Ok(G); }'
refuse "S6 a closure's captured copy" "$MSG - 'n' is the struct 'S8'" "$H"'fn f(): i64 { var n: S8; var c = || { var t, v = Ok(n); return v; }; return fncall0(c); }'
refuse "S7 a generic's instance, T = S16" "$MSG - 'x' is the struct 'S16', passed to 'Ok'" "$H"'fn g<T>(x: T): Result { return Ok(x); }
fn f(): Result { var n: S16; return g(n); }'
refuse "S8 a generic's instance, T = S8" "$MSG - 'x' is the struct 'S8', passed to 'Ok'" "$H"'fn g<T>(x: T): Result { return Ok(x); }
fn f(): Result { var n: S8; return g<S8>(n); }'
refuse "S9 a method's result" "$MSG - 'S8.dup' returns the struct 'S8'" "$H"'impl S8 { fn dup(self): S8 { var n: S8; n.z = self.z; return n; } }
fn f(): Result { var n: S8; return Ok(n.dup()); }'
refuse "S10 an operator's result" "$MSG - 'S16.add' returns the struct 'S16'" "$H"'impl S16 { fn add(self, o: S16): S16 { var n: S16; n.a = self.a + o.a; return n; } }
fn f(): Result { var a: S16; var b: S16; return Ok(a + b); }'
refuse "S11 top level: a global" "error:<source>:14:15: $MSG - 'G' is the struct 'S8'" "$H"'var G: S8 = S8 { 1, 2 };
var t, v = Ok(G);
'
refuse "S12 top level: Some of a 16 B global" "$MSG - 'G' is the struct 'S16', passed to 'Some'" "$H"'var G: S16 = S16 { 1, 2 };
var t, v = Some(G);
'
refuse "S13 top level: *P" "$MSG - '*P' is the struct 'S16'" "$H"'var G: S16 = S16 { 1, 2 };
var P: *S16 = &G;
var t, v = Ok(*P);
'
refuse "S14 top level: a call (8 B)" "$MSG - 'mk' returns the struct 'S8'" "$H"'fn mk(): S8 { var n: S8; n.z = 3; return n; }
var t, v = Ok(mk());
'
refuse "S15 top level: a call (16 B)" "$MSG - 'mk' returns the struct 'S16'" "$H"'fn mk(): S16 { var n: S16; n.a = 3; return n; }
var t, v = Err(mk());
'
refuse "S16 top level: a program's own variant" "$MSG - 'G' is the struct 'S16', passed to 'Vv'" "$H"'var G: S16 = S16 { 1, 2 };
var t, v = Vv(G);
'
refuse "S17 two in one fn: each reported" "$MSG - 'm' is the struct 'S16', passed to 'Err'" "$H"'fn f(): Result { var n: S8; var m: S16; if (n.z == 0) { return Ok(n); } return Err(m); }' 2
refuse "S18 a named argument: its own rule" "'Ok' takes no named arguments" "$H"'fn f(): Result { var n: S8; return Ok(v: n); }'
# S19 (met beside D6): a top-level call over 16 B refuses itself (a struct result needs a fn's frame); the payload's line
# followed it at the same token. One error now (`_bx_pcmpe_arg` asks `_ssc_arg` only when the argument reported nothing).
refuse "S19 top level: a 24 B call, the call's one refusal" "'mk' returns a struct by value, and a struct result needs storage in a fn's frame" "$H"'fn mk(): S24 { var n: S24; n.a = 3; return n; }
var t, v = Ok(mk());
'
# S20 (met beside a19): an if expression's struct (8 B; over 8 B its branch is refused) is a VALUE, named as written —
# its record (`_ie_struct_result`) has no fn, and the refusal named the struct as one: "'S8' returns the struct 'S8'".
refuse "S20 an if expression (8 B), named as written" "$MSG - 'if (c) { n } else { q }' is the struct 'S8', passed to 'Ok'" "$H"'fn f(c): Result { var n: S8; var q: S8; return Ok(if (c) { n } else { q }); }'

# ── axis 4: what carries a record ──
echo "=== axis 4 (anti-vacuous): a pointer, a handle, a Str, a field, packed bytes, an ordinary untyped fn ==="
accept "K1 Ok(p) of a *T, read back" "$H"'var G: S8 = S8 { 26, 56 };
fn rd(p: *S8): i64 { return p.a; }
fn f(): Result { var p: *S8 = &G; return Ok(p); }
fn m(): i64 { var t, v = f(); return rd(v); }
sys_exit_group(m());
' 56
accept "K2 Ok(h) of a handle" "$H"'fn f(): Result { var h: S16 = alloc(16); h.a = 26; h.b = 56; return Ok(h); }
fn m(): i64 { var t, v = f(); var q: S16 = v; return q.b; }
sys_exit_group(m());
' 56
accept "K3 Ok(s) of a Str" "$H"'fn f(): Result { var s = str_from("abcd"); return Ok(s); }
fn m(): i64 { var t, v = f(); return str_len(v); }
sys_exit_group(m());
' 4
accept "K4 Ok(n.a), a field of the value" "$H"'fn f(): Result { var n: S8; n.z = 26; n.a = 56; return Ok(n.a); }
fn m(): i64 { var t, v = f(); return v; }
sys_exit_group(m());
' 56
accept "K5 Ok(load64(&n)), the bytes packed" "$H"'fn f(): Result { var n: S8; n.z = 26; n.a = 56; return Ok(load64(&n)); }
fn m(): i64 { var t, v = f(); return v >> 32; }
sys_exit_group(m());
' 56
accept "K6 Ok(&G), a *T field, a : *T call" "$H"'var G: S24 = S24 { 26, 56, 3 };
struct H { p: *S24; }
fn gp(): *S24 { return &G; }
fn rd(p: *S24): i64 { return p.b; }
fn f(k): Result { var h: H; h.p = &G; if (k == 0) { return Ok(&G); } if (k == 1) { return Ok(h.p); } return Ok(gp()); }
fn m(): i64 { var t, v = f(0); var t1, v1 = f(1); var t2, v2 = f(2); return rd(v) + rd(v1) - rd(v2); }
sys_exit_group(m());
' 56
accept "K7 Ok(mk().b), a call's field" "$H"'fn mk(): S16 { var n: S16; n.a = 1; n.b = 56; return n; }
fn f(): Result { return Ok(mk().b); }
fn m(): i64 { var t, v = f(); return v; }
sys_exit_group(m());
' 56
accept "K8 a generic at i64 and *T" "$H"'var G: S16 = S16 { 1, 55 };
fn g<T>(x: T): Result { return Ok(x); }
fn rd(p: *S16): i64 { return p.b; }
fn m(): i64 { var t, v = g(1); var t2, v2 = g(&G); return v + rd(v2); }
sys_exit_group(m());
' 56
accept "K9 a nullary variant" "$H"'fn f(): Option { return None(); }
fn h() { return Nn(); }
fn m(): i64 { var t = f(); var u = h(); if (t == None) { if (u == Nn) { return 56; } } return 1; }
sys_exit_group(m());
' 56
accept "K10 ok_via(0, n): an ordinary untyped fn takes the word (D5 (a))" "$H"'fn f(): Result { var n: S8; n.z = 26; n.a = 56; return ok_via(0, n); }
fn m(): i64 { var t, v = f(); return v >> 32; }
sys_exit_group(m());
' 56

# ── axis 5: a vector value into any variant constructor (D101 / D24's untyped parameter) ──
echo "=== axis 5: a vector value into a : stack or boxed constructor ==="
VMSG="a vector value cannot be passed to an integer parameter"
VB='enum Bx { Bv(x); B2(x, y); }
'
refuse "V1 Ok(w), a vector local" "$VMSG - 'w' is a vector, passed to 'Ok'" "$H"'fn f(): Result { var w: f64v2; return Ok(w); }'
refuse "V2 Some(mkv()), a vector call" "$VMSG - 'mkv' returns a vector, passed to 'Some'" "$H"'fn mkv(): f64v2 { var w: f64v2; return w; }
fn f(): Option { return Some(mkv()); }'
refuse "V3 Err(*p), p a *f64v2" "$VMSG - '*p' is a vector, passed to 'Err'" "$H"'fn f(p: *f64v2): Result { return Err(*p); }'
refuse "V4 Vv(w), an i32v4 parameter" "$VMSG - 'w' is a vector, passed to 'Vv'" "$H"'fn f(w: i32v4) { return Vv(w); }'
refuse "V5 Bv(w), a boxed constructor" "$VMSG - 'w' is a vector, passed to 'Bv'" "$H$VB"'fn f(): i64 { var w: f64v2; return Bv(w); }'
refuse "V6 B2(1, w), a boxed two-field one" "$VMSG - 'w' is a vector, passed to 'B2'" "$H$VB"'fn f(): i64 { var w: f64v2; return B2(1, w); }'
refuse "V7 Ok(wa), an array of vectors" "$VMSG - 'wa' is an array of vectors, passed to 'Ok'" "$H"'fn f(): Result { var wa: f64v2[2]; return Ok(wa); }'
refuse "V8 top level: Ok(mkv())" "$VMSG - 'mkv' returns a vector, passed to 'Ok'" "$H"'fn mkv(): f64v2 { var w: f64v2; return w; }
var t, v = Ok(mkv());
'
accept "VK1 Ok(&w) and a lane carry" "$H$VB"'fn f(k): Result { var w: f64v2; store64(&w, 56); if (k == 0) { return Ok(load64(&w)); } return Ok(&w); }
fn m(): i64 { var t, v = f(0); var t2, v2 = f(1); var b = Bv(v); if (v2 != 0) { return load64(b + 8); } return 0; }
sys_exit_group(m());
' 56

# ── axis 6: a boxed variant's constructor (6.7.21's a19) ──
echo "=== axis 6: a struct value into a boxed constructor ==="
B0='include "lib/syscalls.cyr"
include "lib/alloc.cyr"
struct S16 { a; b; }
enum B { V(x); }
fn mk(): i64 { var n: S16; n.a = 26; n.b = 56; return V(n); }
fn m(): i64 { alloc_init(); var b = mk(); var p: S16 = load64(b + 8); return p.b; }
syscall(60, m());
'
B0W="error:<source>:5:57: $MSG - 'n' is the struct 'S16', passed to 'V' - $TAIL"
refuse "B0 the staged repro, verbatim" "$B0W" "$B0"
BX='enum Bx { Bv(x); B2(x, y); }
'
for N in 4 8 16 24; do
    refuse "BL$N a local into Bv" "$MSG - 'n' is the struct 'S$N', passed to 'Bv' - $TAIL" \
        "$H$BX"'fn f(): i64 { var n: S'$N'; return Bv(n); }'
    refuse "BP$N a by-value parameter into B2's second" "$MSG - 'n' is the struct 'S$N', passed to 'B2' - $TAIL" \
        "$H$BX"'fn f(n: S'$N'): i64 { return B2(1, n); }'
    refuse "BF$N a struct-typed field into B2's first" "$MSG - 'w.n$N' is the struct 'S$N', passed to 'B2' - $TAIL" \
        "$H$BX"'fn f(w: *W): i64 { return B2(w.n'$N', 0); }'
    refuse "BC$N a struct-returning call into Bv" "$MSG - 'mk' returns the struct 'S$N', passed to 'Bv' - $TAIL" \
        "$H$BX"'fn mk(): S'$N' { var n: S'$N'; return n; }
fn f(): i64 { return Bv(mk()); }'
    refuse "BD$N *p of a *T into Bv" "$MSG - '*p' is the struct 'S$N', passed to 'Bv' - $TAIL" \
        "$H$BX"'fn f(p: *S'$N'): i64 { return Bv(*p); }'
done
refuse "BS1 Bv((n)) at 8 B" "$MSG - 'n' is the struct 'S8', passed to 'Bv'" "$H$BX"'fn f(): i64 { var n: S8; return Bv((n)); }'
refuse "BS2 var b = Bv(n); a statement's value" "$MSG - 'n' is the struct 'S16', passed to 'Bv'" "$H$BX"'fn f(): i64 { var n: S16; var b = Bv(n); return b; }'
refuse "BS3 a global in a fn" "$MSG - 'G' is the struct 'S24', passed to 'Bv'" "$H$BX"'var G: S24 = S24 { 1, 2, 3 };
fn f(): i64 { return Bv(G); }'
refuse "BS4 a closure's captured copy" "$MSG - 'n' is the struct 'S8', passed to 'Bv'" "$H$BX"'fn f(): i64 { var n: S8; var c = || { return Bv(n); }; return fncall0(c); }'
refuse "BS5 a generic's instance, T = S16" "$MSG - 'x' is the struct 'S16', passed to 'Bv'" "$H$BX"'fn g<T>(x: T): i64 { return Bv(x); }
fn f(): i64 { var n: S16; return g(n); }'
refuse "BS6 a method's result" "$MSG - 'S8.dup' returns the struct 'S8', passed to 'Bv'" "$H$BX"'impl S8 { fn dup(self): S8 { var n: S8; n.z = self.z; return n; } }
fn f(): i64 { var n: S8; return Bv(n.dup()); }'
refuse "BS7 an operator's result" "$MSG - 'S16.add' returns the struct 'S16', passed to 'B2'" "$H$BX"'impl S16 { fn add(self, o: S16): S16 { var n: S16; n.a = self.a + o.a; return n; } }
fn f(): i64 { var a: S16; var b: S16; return B2(0, a + b); }'
refuse "BS8 top level: a global" "error:<source>:15:12: $MSG - 'G' is the struct 'S8', passed to 'Bv'" "$H$BX"'var G: S8 = S8 { 1, 2 };
var b = Bv(G);
'
refuse "BS9 top level: *P into B2" "$MSG - '*P' is the struct 'S16', passed to 'B2'" "$H$BX"'var G: S16 = S16 { 1, 2 };
var P: *S16 = &G;
var b = B2(*P, 0);
'
refuse "BS10 top level: a call (8 B)" "$MSG - 'mk' returns the struct 'S8', passed to 'Bv'" "$H$BX"'fn mk(): S8 { var n: S8; n.z = 3; return n; }
var b = Bv(mk());
'
refuse "BS11 B2(n, m): the statement's first, one error" "$MSG - 'n' is the struct 'S8', passed to 'B2'" "$H$BX"'fn f(): i64 { var n: S8; var m: S16; return B2(n, m); }'
refuse "BS11b two statements: each reported" "$MSG - 'm' is the struct 'S16', passed to 'B2'" "$H$BX"'fn f(): i64 { var n: S8; var m: S16; var b = Bv(n); return B2(0, m); }' 2
refuse "BS12 a generic boxed enum's constructor" "$MSG - 'n' is the struct 'S16', passed to 'Gv'" "$H"'enum Gb<T> { Gv(T); Gn; }
fn f(): i64 { var n: S16; return Gv(n); }'
refuse "BS13 an if expression (8 B), named as written" "$MSG - 'if (c) { n } else { q }' is the struct 'S8', passed to 'Bv'" "$H$BX"'fn f(c): i64 { var n: S8; var q: S8; return Bv((if (c) { n } else { q })); }'
accept "BK1 a handle, a *T, packed bytes, a field: read back" "$H$BX"'var G: S24 = S24 { 26, 56, 3 };
fn rd(p: *S24): i64 { return p.b; }
fn m(): i64 {
    var h: S16 = alloc(16); h.a = 1; h.b = 56;
    var n: S8; n.z = 26; n.a = 56;
    var b1 = Bv(h); var q: S16 = load64(b1 + 8);
    var b2 = B2(0, &G);
    var b3 = Bv(load64(&n));
    var b4 = B2(n.a, h.b);
    if (q.b != 56) { return 1; }
    if (rd(load64(b2 + 16)) != 56) { return 2; }
    if ((load64(b3 + 8) >> 32) != 56) { return 3; }
    if (load64(b4 + 8) + load64(b4 + 16) != 112) { return 4; }
    return 56;
}
sys_exit_group(m());
' 56
accept "BK2 a Str, z | (a << 32) packed: read back" "$H$BX"'fn m(): i64 {
    var s: Str = str_from("abc");
    var b1 = Bv(s);
    var b2 = B2(26 | (56 << 32), 0);
    if (str_len(load64(b1 + 8)) != 3) { return 1; }
    if ((load64(b2 + 8) >> 32) != 56) { return 2; }
    return 56;
}
sys_exit_group(m());
' 56

# ── the cross legs: the frontend refusal is every backend's (each compiler built from this tree; Mach-O x86_64 is
#    CYRIUS_MACHO=1 on this compiler, Mach-O arm64 CYRIUS_MACHO_ARM=1 on the aarch64 one, PE CYRIUS_TARGET_WIN=1) ──
CC0=$CC
leg() {  # $1 leg — the rows on the compiler $CC and the environment the caller exported
    refuse "X [$1] R1" "$R1W" "$R1"
    refuse "X [$1] R2" "$R2W" "$R2"
    refuse "X [$1] L4" "$MSG - 'n' is the struct 'S4', passed to 'Ok'" "$H"'fn f(): Result { var n: S4; return Ok(n); }'
    refuse "X [$1] V1" "$VMSG - 'w' is a vector, passed to 'Ok'" "$H"'fn f(): Result { var w: f64v2; return Ok(w); }'
    refuse "X [$1] B0" "$B0W" "$B0"
    accept "X [$1] K5" "$H"'fn f(): Result { var n: S8; n.z = 26; n.a = 56; return Ok(load64(&n)); }
fn m(): i64 { var t, v = f(); return v >> 32; }
sys_exit_group(m());
'
}
build() {  # $1 leg  $2 source fork -> $D/cc_$1, or a FAIL
    rc=0
    "$CC0" < "src/$2.cyr" > "$D/cc_$1" 2> /dev/null || rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$D/cc_$1" ]; then
        printf '  FAIL: %s: src/%s.cyr did not build\n' "$1" "$2"; fail=$((fail + 1)); return 1
    fi
    chmod +x "$D/cc_$1"
    return 0
}
echo "=== the cross legs: aarch64, Mach-O arm64, Mach-O x86_64, cx, PE ==="
if build aarch64 main_aarch64; then
    CC="$D/cc_aarch64"; leg aarch64
    CYRIUS_MACHO_ARM=1; export CYRIUS_MACHO_ARM; leg macho_arm64; unset CYRIUS_MACHO_ARM
    CC=$CC0
fi
CYRIUS_MACHO=1; export CYRIUS_MACHO; leg macho_x86; unset CYRIUS_MACHO
if build cx main_cx; then CC="$D/cc_cx"; leg cx; CC=$CC0; fi
CYRIUS_TARGET_WIN=1; export CYRIUS_TARGET_WIN; leg pe; unset CYRIUS_TARGET_WIN

echo "stack_payload_struct_refused: $pass passed, $fail failed ($nrows rows)"
# FLOOR (6.7.21): 2 + 20 + 20 + 10 + 9 + (1 + 20 + 14 + 2, axis 6) + 5 legs x 6 = 128. A lost block (a loop dropped, a
# leg skipped) is RED, not a shorter green.
if [ "$nrows" -lt 128 ]; then
    echo "FAIL: stack_payload_struct_refused ran $nrows rows, under its floor of 128"; exit 1
fi
[ "$fail" -eq 0 ] || exit 1
exit 0
