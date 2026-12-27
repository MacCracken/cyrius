#!/bin/sh
# attribute_lands_on_its_item.sh — 6.6.17 (rows A-C) and 6.7.20's D9 (section D). A fn attribute (`#must_use`,
# `#pure`, `#io`, `#alloc`, `#inline`, `#regalloc`, `#naked`, `#deprecated`) belongs to the definition it precedes —
# including an `impl` method — and does what it does on a top-level fn; one that no fn takes is reported at its own
# token and dropped (section D). 6.8.4: `#naked` leaves no byte before the body (E) and is every instance's of a
# generic (F).
#
# ⛔ THE DEFECTS (measured on the 6.6.17-open compiler):
#   A. an attribute armed before a top-level STATEMENT that first instantiates a generic
#      (`#must_use` / `y = g<i32>(1);` / `fn b()`) was consumed by the instance, which PARSE_FN_DEF
#      emits: `b();` was silent (it warns with `y = 7;` in that place) — `_attr_park`;
#   B. an `impl` body took only `pub` and `fn`: any directive before a method was "expected '}',
#      got unknown" — `_impl_attrs`;
#   C. the dot call `p.m(..);` never had the #must_use discard check, nor `#pure`'s #io / #alloc
#      check (a method could not carry the attributes, so neither was reachable before B).
# `#deprecated`'s rows (an impl method, the generic-instance case) are in
# deprecated_every_call_path.sh fixtures `impl_attr` and `geninst`.
#
# E. ⛔ 6.8.4 — A `#naked` FN STORES NOTHING IN ITS CALLER'S FRAME. It has no prologue, but two stores were emitted
# ahead of its body: the hidden pointer of a struct it returns and a vector parameter's register(s). With no frame of
# its own they went into a slot of its caller. Every image this tree writes, by offset: no byte before the body. What
# the caller then holds: tests/tcyr/crossos/naked_fn_caller_frame.tcyr.
# mutant: naked_stores_retptr src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "if (_cur_fn_ret_stash > 0 && _cur_fn_naked == 0) {" => "if (_cur_fn_ret_stash > 0) {" -> "E bytes before a #naked body [main]"
# mutant: naked_stores_vector src/frontend/parse/fn/def.cyr _fn_vparm_home "if (_cur_fn_naked == 1) { return 0; }" => "" -> "E bytes before a #naked body [main_aarch64]"
#
# F. ⛔ 6.8.4 — `#naked` ON A GENERIC FN HOLDS FOR ITS INSTANCES. It reached the template's own body alone: an instance
# had a frame, and the `ret` in its `asm` left with the frame open (rc 139 on x86_64, a wrong value on aarch64 and
# riscv64), rc 0 and not a word from the compiler. Pass 1 notes the attribute on the fn (`_prescan_eff_take`) and
# `_inst_parse` gives it back for each instance, and for nothing else. Rows, on every compiler whose programs this box
# runs: the report's program verbatim; an instance made above and below the template, at several types, of a method,
# from a generic's body; the modes that treat a `#naked` fn by name; whose attribute it is (a statement or a block
# between, a plain generic's instance, a redefinition, one dropped); the checks of a `#naked` body, once each; six
# parameters at most.
# mutant: naked_instance_framed src/frontend/parse/fn/generic.cyr _inst_parse "{ _naked_pending = 1; }" => "{ }" -> "F report [main]"
# mutant: naked_unarmed_in_block src/frontend/parse/fn/def.cyr _pss_attr "|| t == 127 || t == 133" => "|| t == 127" -> "F a generic in a top-level block"
# mutant: naked_past_its_block src/frontend/parse/fn/def.cyr _pre_drop_from "if (_pre_naked_dp >= d) { _pre_naked_pending = 0; }" => "" -> "F dropped at its block's end"
# mutant: naked_past_a_declaration src/frontend/parse/fn/sig.cyr _pre_attr_drop "_pre_naked_pending = 0;" => "" -> "F dropped at a declaration"
# mutant: naked_of_an_earlier_definition src/frontend/parse/fn/sig.cyr _prescan_eff_take "GFLG(S, fi) & (0 - 8388609)" => "GFLG(S, fi)" -> "F a redefinition without it"
# mutant: naked_kept_for_the_next src/frontend/parse/fn/sig.cyr _prescan_eff_take "_pre_naked_pending = 0;" => "" -> "F a plain generic below a #naked one"
# mutant: naked_takes_seven src/frontend/parse/fn/def.cyr _PARSE_FN_DEF_IMPL "if (pc > 6) {" => "if (pc > 7) {" -> "F seven parameters"
# mutant: naked_on_cx src/frontend/parse/fn/def.cyr _tl_arm1 "if (_TARGET_CX == 0) { _pre_naked_pending" => "if (1 == 1) { _pre_naked_pending" -> "F ways to an instance [main_cx]"
#
# Each row asserts the EXACT set of warning lines, so a missing, a doubled and a misplaced warning
# are all red, plus the run's exit code where the program runs. Exit 77 = could not run.
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 77
. "$ROOT/tests/gates/gate.inc"
. "$ROOT/tests/gates/drivers.inc"
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: attribute_lands_on_its_item: no compiler at $CC"; exit 77; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "SKIP: attribute_lands_on_its_item: mktemp -d failed"; exit 77; }
export WINEPREFIX="$T/wp"   # section F's runs of a PE
trap '_wine_down "$T/wp"; rm -rf "$T"' EXIT

pass=0
fail=0
# $1 label  $2 source  $3 grep pattern for the counted warnings  $4 wanted line list ("3 7 ")
#   $5 wanted exit code of the program
row() {
    printf '%s' "$2" > "$T/a.cyr"
    crc=0
    "$CC" < "$T/a.cyr" > "$T/a.bin" 2> "$T/a.err" || crc=$?
    if [ "$crc" -ne 0 ]; then
        echo "  FAIL: $1 did not compile (rc $crc): $( { grep -v '^note' "$T/a.err" || true; } | head -1)"; fail=$((fail + 1)); return
    fi
    got=$( { grep -- "$3" "$T/a.err" || true; } | sed -n 's/^warning:<source>:\([0-9]*\):.*/\1/p' | tr '\n' ' ')
    if [ "$got" != "$4" ]; then
        echo "  FAIL: $1 warned on lines {$got}, want {$4}"; { grep '^warning' "$T/a.err" || true; } | head -6 | sed 's/^/      /'
        fail=$((fail + 1)); return
    fi
    chmod +x "$T/a.bin"
    rrc=0
    "$T/a.bin" > /dev/null 2>&1 || rrc=$?
    if [ "$rrc" -ne "$5" ]; then echo "  FAIL: $1 ran rc $rrc, want $5"; fail=$((fail + 1)); return; fi
    echo "  ok: $1"; pass=$((pass + 1))
}

row A1 'include "lib/syscalls.cyr"
fn g<T>(x: T): T { return x + 6; }
var y = 0;
#must_use
y = g<i32>(1);
fn b(): i64 { return 3; }
fn m(): i64 { b(); var k = g<i32>(2); return y + k; }
syscall(60, m());
' "#must_use result of" "7 " 15

row A2 'include "lib/syscalls.cyr"
fn g<T>(x: T): T { return x + 6; }
#io
fn io_f(): i64 { return 2; }
var y = 0;
#pure
y = g<i32>(1);
fn b(): i64 { return io_f(); }
fn m(): i64 { return y + b(); }
syscall(60, m());
' "#pure fn calls" "8 " 9

row B1 'include "lib/syscalls.cyr"
struct P { x; }
impl P {
    #must_use
    fn mu(self): i64 { return 2; }
    #inline
    fn inl(self): i64 { return 4; }
    #regalloc
    fn ra(self): i64 { var a = 1; var b = 2; return a + b; }
    #assert sizeof(P) == 8
    fn me(self: P): P { return self; }
    fn plain2(self, a): i64 { return a; }
}
fn m(): i64 {
    var p = P { 1 };
    p.mu();
    p.me().mu();
    var k = p.mu();
    p.plain2(p.mu());
    P_mu(&p);
    return k + p.inl() + p.ra();
}
syscall(60, m());
' "#must_use result of" "16 17 20 " 9

row C1 'include "lib/syscalls.cyr"
struct P { x; }
impl P {
    #io
    fn io(self): i64 { return 3; }
    #alloc
    fn al(self): i64 { return 4; }
    #pure
    fn pu(self: *P): i64 { return self.io(); }
}
#pure
fn pf(p: *P): i64 { return p.io() + p.al(); }
fn m(): i64 { var p = P { 1 }; return pf(&p) + p.pu(); }
syscall(60, m());
' "#pure fn calls" "9 12 12 " 10


# ══ D. 6.7.20's D9 (the user, 2026-12-12: "Warn + drop; --strict errors") and D11 (2026-12-13: an impl too) ══════════
# An attribute other than `#deprecated` before a var / const / struct / enum / union (and trait / impl / use, the
# same rule for every declaration that is not a fn — D11 for the impl), `#deprecated` before any of them but a
# top-level var / const (6.7.20's D2 takes those), any attribute inside a fn body, and one left at the end of its
# block, of an impl body or of the file: a WARNING at the attribute — "#X applies to a fn; it is followed by var 'V'
# (line N), so it is dropped" — and no fn takes it; under --strict the same report is an ERROR (no binary).
#
# ⛔ THE DEFECT (measured on 6.7.19 / 4bac72c96, bhava's table verbatim): the pending flag rode to the next fn defined
# anywhere below: `#must_use` / `var X = 1;` / `fn f` warned "#must_use result of 'f' is discarded" at f's discarded
# call, `#deprecated` before a struct warned at every call of the next fn with the struct's message, `#inline` was
# taken silently by a two-parameter next fn (its binary identical to one with `#inline` written on it), `#naked`
# failed the build naming the next fn ("return is not allowed in a #naked fn"), `#pure` / `#io` / `#alloc` marked
# it — before a var, a const, a struct, an enum and a union alike; in a fn body (a closure's too), at a top-level
# block's end and an impl body's end (there: a trait default the impl inherits); and in pass 1's walk, so a
# `#pure` caller ABOVE the next fn warned too. An attribute before an `impl` marked its FIRST method only: `#naked` /
# `impl P { fn m(self): i64 { return 1; } }` failed the build ("return is not allowed in a #naked fn") — and one whose
# body is asm ending in its own `ret` / `iretq` compiled and ran frameless —, `#inline` / `#regalloc` changed m's
# code, `#must_use` / `#deprecated` / `#pure` / `#io` / `#alloc` marked m — in both passes.
# D11 (the user, 2026-12-13): it is a stray as the others are; the method's own attribute, inside the body, is its.
#
# ⭐ THE FIX (src/frontend/parse/fn/def.cyr): pass 2 records each armed attribute's token (`_attr_rec`, `_tl_arm2`,
# `_tl_dep_arm`); the zone scan's declarations (`_attr_decl2`), PARSE_PROG's var / const / declaration at the
# attribute's own scope (`_attr_stmt`) and its end (`_attr_end`), an impl body's `}` and a member that is not a fn
# report and drop it (`_attr_drop`); a fn body reports it where it stands (`_attr_body`), once per token; a fn takes
# every slot (`_attr_taken`); a generic instance parks them (`_attr_slots_park`). Pass 1 drops its own pairs at the
# same places (`_tl_decl1`, `_dep_decl_end`, the tail walk, `_pss_attr` by brace depth, an impl body's end).
#
# ROWS — the compilers built FROM THIS TREE (x86, PE through main.cyr, PE through main_win.cyr, the aarch64 cross, cx,
# the aarch64-native fork under qemu-aarch64 when present). For each fixture, on each compiler:
#   1. rc 0, a binary, and the WHOLE stderr (notes aside) exactly the fixture's want, line for line — every D9 line
#      at its attribute with its follower and line, and the fn after each unmarked (any leak — a discard warning, a
#      deprecation, a `#pure` report, "#inline ignored", the #naked error — is an extra line);
#   2. the attribute-free twin (each `#W`-marked attribute blanked, a marked `#deprecated("m")` -> `#assert 1, "m";`)
#      compiles to a BYTE-IDENTICAL binary — #inline, #naked and #regalloc changed no code — with the want's other
#      lines only (the positive rows: an attribute over a statement is still the next fn's);
#   3. (zone) --strict: rc != 0, no binary, each D9 line an `error:` with "--strict refuses an attribute no fn takes"
#      and its excerpt;
# and on x86 the program runs (exit 0). Fixtures: zone (every attribute x every declaration kind, generated), late
# (after the first statement, through a generic instance's statement), body (fn, closure, generic and #inline bodies,
# a block's end), blocks (top-level blocks, pass 1's forward calls), impl (before it — each attribute, an inherent and a
# trait impl, `pub` / `public`, over `#assert`, the first method unmarked in both passes, a method's own attribute
# still its (the control) — and its body's end), eof, pass1 (each declaration kind, an impl body's end and a late var
# / const directly before a fn early() calls ahead of it); plus the filed repros verbatim (the issue's, and D11's
# `#naked` / `impl P`, --strict too), D11's remedy (x86: `#naked` on an asm method inside the body runs 7), and (x86)
# an impl member that is not a fn, a late struct and a late / block impl, whose own refusals stand.
#
# MUTATION LEDGER (6.7.20, measured: a scratch copy of the tree with ONE edit, its compilers rebuilt by this gate):
#   a. `_attr_decl2` returns at once (the zone's declarations, an impl member)  -> 44 red (zone, zone --strict,
#        impl, pass1, the filed repros, refused)
#   b. `_attr_stmt` returns at once (PARSE_PROG's var / const / declaration)      -> 19 red (late, blocks, pass1, refused)
#   b2. `_attr_stmt` without its `const` (a late one, a top-level block's)        -> 18 red (late, blocks: BK / BJ, pass1)
#   c. `_attr_end` returns at once (a block's and the file's end)                -> 12 red (blocks, eof)
#   d. `_tl_arm2` arms in a fn body; o. `_tl_dep_arm` the same for #deprecated  -> 6 red each (body)
#   e. PARSE_IMPL without its `}` drop                                           -> 12 red (impl, pass1)
#   f. `_attr_taken` empties nothing (a fn leaves its attributes recorded)       -> 45 red (every fixture)
#   g. `_attr_park` without `_attr_slots_unpark` (a generic instance's statement)  -> 6 red (late)
#   p. `_dep_decl_end` without `_attr_clear(7)` (a taken #deprecated stays)      -> 6 red (zone)
#   pass 1: h. `_tl_decl1` without `_pre_attr_drop`                              -> 6 red (pass1)
#   i. `_dep_decl_end` without `_pre_attr_drop`                                  -> 18 red (late, pass1, the filed repro)
#   j. `_pss_attr` without its var / const / `}` drop                            -> 6 red (blocks)
#   k. the tail walk without its declaration arm; n. `_impl_member_bad` (pass 1) without its drop -> 1 red each
#        (refused)
#   l1. the zone's impl without the drop, both passes (6.7.19; the dprop review's restore) -> 37 red (zone, zone
#        --strict, impl, pass1, D11's repro and --strict); with l4 too (22830e640's src) -> 38
#   l1a / l1b. only pass 2's (`_tl_scan2_def`) / only pass 1's (`_tl_scan1_mode`) -> 37 / 18 red (impl, zone, --strict)
#   l2 / l3. the zone's trait / use without the drop                              -> 6 (pass1) / 18 red
#   l4. `_attr_item_kw` names a trait impl by its trait alone (`impl 'Tr'`)       -> 7 red (impl, refused)
#   m. `_prescan_impl_body` without its end drop                                 -> 12 red (impl, pass1)
#   q. PARSE_IMPL's `_impl_attrs(S, 1)` -> `(S, 0)` (a method's own attribute dropped) -> 14 red (impl, pass1,
#        refused, and the `#naked`-inside control: its asm method gets a frame and its own `ret` crashes, rc 139)

"$CC" < src/main.cyr > "$T/x86" 2> "$T/eb" || { echo "FAIL attribute_lands_on_its_item: could not build src/main.cyr"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
CC="$T/x86"   # it builds the rest
printf '#!/bin/sh\nCYRIUS_TARGET_WIN=1 exec "%s" "$@"\n' "$T/x86" > "$T/pe_main"; chmod +x "$T/pe_main"
COMPILERS="x86 pe_main"
for f in $(drivers here!=none driver!=main); do   # tests/gates/drivers.inc
    crc=0; drv_cc "$f" "$T" || crc=$?
    case $crc in
        0) COMPILERS="$COMPILERS $f" ;;
        77) echo "  SKIP (named): $f — $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)) ;;
        *) echo "FAIL attribute_lands_on_its_item: $DRV_WHY"; exit 1 ;;
    esac
done
mkdir -p "$T/fx"
# twin FIXTURE OUT — the `#W`-marked attributes blanked; a marked `#deprecated("m")` becomes `#assert 1, "m";`, so the
# string pool (emitted whole) is the same.
twin() {
    sed -e '/#W[0-9]*$/ s/#deprecated(\("[^"]*"\))[ ]*#W[0-9]*$/#assert 1, \1;/' \
        -e '/#W[0-9]*$/ { s/#must_use / /g; s/#pure / /g; s/#io / /g; s/#alloc / /g; s/#naked / /g; s/#inline / /g; s/#regalloc / /g; }' \
        "$1" > "$2"
}
gen_zone() {
    printf '# generated: each fn attribute before each declaration that is not a fn (6.7.20 D9)\ninclude "lib/syscalls.cyr"\n#io\nfn wr(): i64 { return 0; }\nstruct P { x; }\n#pure\nfn early(): i64 { return nextfn(1, 2, 3); }\n' > "$1"
    : > "$2"
    ln=8; i=0; ms=""
    for a in must_use pure io alloc naked inline regalloc deprecated; do
        for d in var const struct enum union trait impl use; do
            i=$((i + 1))
            case $d in
                var) dl="var V$i = $i;"; it="var 'V$i'" ;;
                const) dl="const C$i = $i;"; it="const 'C$i'" ;;
                struct) dl="struct S$i { a; }"; it="struct 'S$i'" ;;
                enum) dl="enum E$i { E${i}_A = 1; }"; it="enum 'E$i'" ;;
                union) dl="union U$i { a; b; }"; it="union 'U$i'" ;;
                trait) dl="trait T$i { fn t$i(self): i64; }"; it="trait 'T$i'" ;;
                impl) dl="impl P { fn m$i(self): i64 { return $i; } }"; it="impl 'P'"; ms="$ms p.m$i();" ;;
                use) dl="use mm.f$i;"; it="use 'mm.f$i'" ;;
            esac
            ap="applies to a fn"; al="#$a"
            if [ "$a" = deprecated ]; then ap="applies to a fn or a top-level var / const"; al='#deprecated("use NEW")'; fi
            if [ "$a" = deprecated ] && { [ "$d" = var ] || [ "$d" = const ]; }; then
                printf '%s\n%s\n' "$al" "$dl" >> "$1"   # 6.7.20's D2: the global's own (unread: no warning)
            else
                printf '%s   #W\n%s\n' "$al" "$dl" >> "$1"
                printf 'warning:<source>:%d:1: #%s %s; it is followed by %s (line %d), so it is dropped\n' \
                    "$ln" "$a" "$ap" "$it" $((ln + 1)) >> "$2"
            fi
            ln=$((ln + 2))
        done
    done
    printf 'fn nextfn(a, b, c): i64 { wr(); var s = a + b; return s + c; }\n#pure\nfn caller(): i64 { return nextfn(1, 2, 4); }\n' >> "$1"
    printf 'fn main(): i64 { var p = P { 1 };%s nextfn(1, 2, 3); return caller() + early() - 13; }\nvar rc = main();\nsyscall(60, rc);\n' "$ms" >> "$1"
}

# d9 NAME — rows 1-2 (and the x86 run) for $T/fx/NAME.cyr against $T/fx/NAME.want.
d9() {
    twin "$T/fx/$1.cyr" "$T/fx/$1.tw.cyr"
    { grep -v 'applies to a fn' "$T/fx/$1.want" || true; } > "$T/fx/$1.tw.want"
    for c in $COMPILERS; do
        crc=0; "$T/$c" < "$T/fx/$1.cyr" > "$T/d.bin" 2> "$T/d.err" || crc=$?
        # no image yet is no failure (drv_wrote): the warnings are the front end's, and are held to all the same
        wrote=1; drv_wrote "$c" "$crc" "$T/d.bin" "$T/d.err" "D9 $1 [$c]: the image" || wrote=0
        { grep -v '^note' "$T/d.err" || true; } > "$T/d.got"
        if [ "$wrote" = 0 ] || ! cmp -s "$T/d.got" "$T/fx/$1.want"; then
            echo "  FAIL: D9 $1 [$c]: rc $crc, stderr differs from the want:"; diff "$T/d.got" "$T/fx/$1.want" | head -6 | sed 's/^/      /'
            fail=$((fail + 1)); continue
        fi
        trc=0; "$T/$c" < "$T/fx/$1.tw.cyr" > "$T/d.tw" 2> "$T/d.twe" || trc=$?
        { grep -v '^note' "$T/d.twe" || true; } > "$T/d.twg"
        if [ "$DRV_IMAGE" = 0 ]; then pass=$((pass + 1)); continue; fi
        if [ "$trc" -ne 0 ] || ! cmp -s "$T/d.bin" "$T/d.tw" || ! cmp -s "$T/d.twg" "$T/fx/$1.tw.want"; then
            echo "  FAIL: D9 $1 [$c]: the attribute-free twin differs (rc $trc; binary or stderr)"; diff "$T/d.twg" "$T/fx/$1.tw.want" | head -4 | sed 's/^/      /'
            fail=$((fail + 1)); continue
        fi
        if [ "$c" = x86 ]; then
            chmod +x "$T/d.bin"; rrc=0; "$T/d.bin" > /dev/null 2>&1 || rrc=$?
            if [ "$rrc" -ne 0 ]; then echo "  FAIL: D9 $1 [x86]: the program exits $rrc, want 0"; fail=$((fail + 1)); continue; fi
        fi
        pass=$((pass + 1))
    done
}

gen_zone "$T/fx/zone.cyr" "$T/fx/zone.want"
nz=$(wc -l < "$T/fx/zone.want")
if [ "$nz" -lt 62 ]; then echo "  FAIL: D9 zone: the generated want holds $nz lines, floor 62"; fail=$((fail + 1)); fi
d9 zone
# 3. --strict: the zone's every report an error at its attribute (with its excerpt), and no binary.
sed -e 's/^warning:/error:/' -e 's/, so it is dropped$/, and --strict refuses an attribute no fn takes/' "$T/fx/zone.want" > "$T/fx/zone.strict"
for c in $COMPILERS; do
    src=0; "$T/$c" --strict < "$T/fx/zone.cyr" > "$T/s.bin" 2> "$T/s.err" || src=$?
    if drv_notyet "$c" -; then drv_notyet_row "D9 zone --strict [$c]"; continue; fi   # zone.cyr includes lib/syscalls.cyr
    { grep -E '^(error|warning)' "$T/s.err" || true; } > "$T/s.got"
    nx=$({ grep -c '^    ' "$T/s.err" || true; })
    if [ "$src" -ne 0 ] && [ ! -s "$T/s.bin" ] && cmp -s "$T/s.got" "$T/fx/zone.strict" && [ "$nx" -eq $((nz * 2)) ]; then pass=$((pass + 1))
    else echo "  FAIL: D9 zone --strict [$c]: rc $src, $(wc -c < "$T/s.bin") output bytes, $nx excerpt lines (want $((nz * 2))):"; diff "$T/s.got" "$T/fx/zone.strict" | head -4 | sed 's/^/      /'; fail=$((fail + 1))
    fi
done

cat > "$T/fx/late.cyr" <<'EOF'
# After the first top-level statement: a var / const is a declaration (6.7.20's a3), so an attribute before one is
# reported at the attribute; one before a STATEMENT stays the next fn's (6.6.17).
include "lib/syscalls.cyr"
#io
fn wr(): i64 { return 0; }
fn g<T>(x: T): T { return x + 6; }
#pure
fn early(): i64 { return lf(1, 2, 3) + lf2(); }
var zz = 0;
zz = zz + 1;
#must_use   #W
var L1 = 1;
#pure   #W
const L2 = 2;
#io   #W
var L3 = 3;
#alloc   #W
const L4 = 4;
#naked   #W
var L5 = 5;
#inline   #W
const L6 = 6;
#regalloc   #W
var L7 = 7;
#deprecated("late var")
var L8 = 8;
#pure #io   #W2
var L9 = 9;
#must_use   #W
zz = g<i32>(1) - 7 + zz;
var L10 = 10;
fn lf(a, b, c): i64 { wr(); return a + b + c; }
#must_use
zz = zz + 1;
fn lf2(): i64 { return 0; }
fn main(): i64 { lf(1, 2, 3); lf2(); return early() - 6; }
syscall(60, main() + zz - 2);
EOF
cat > "$T/fx/late.want" <<'EOF'
warning:<source>:11:1: #must_use applies to a fn; it is followed by var 'L1' (line 12), so it is dropped
warning:<source>:13:1: #pure applies to a fn; it is followed by const 'L2' (line 14), so it is dropped
warning:<source>:15:1: #io applies to a fn; it is followed by var 'L3' (line 16), so it is dropped
warning:<source>:17:1: #alloc applies to a fn; it is followed by const 'L4' (line 18), so it is dropped
warning:<source>:19:1: #naked applies to a fn; it is followed by var 'L5' (line 20), so it is dropped
warning:<source>:21:1: #inline applies to a fn; it is followed by const 'L6' (line 22), so it is dropped
warning:<source>:23:1: #regalloc applies to a fn; it is followed by var 'L7' (line 24), so it is dropped
warning:<source>:27:1: #pure applies to a fn; it is followed by var 'L9' (line 28), so it is dropped
warning:<source>:27:7: #io applies to a fn; it is followed by var 'L9' (line 28), so it is dropped
warning:<source>:29:1: #must_use applies to a fn; it is followed by var 'L10' (line 31), so it is dropped
warning:<source>:36:34: #must_use result of 'lf2' is discarded
EOF
d9 late

cat > "$T/fx/body.cyr" <<'EOF'
# Inside a fn body (a closure's, a generic's, an #inline fn's included) an attribute can mark nothing: it is reported
# where it stands, once however often the body is parsed again, and never reaches a fn below.
include "lib/syscalls.cyr"
#io
fn wr(): i64 { return 0; }
fn b1(): i64 {
    #must_use   #W
    var q = 1;
    #deprecated("in a body")   #W
    q = q + 1;
    #pure #io   #W2
    if (q == 2) {
        #alloc   #W
    }
    #naked   #W
    return q;
}
fn b2(): i64 {
    var cl = |x| {
        #inline   #W
        return x + 1;
    };
    return callptr(cl, 1);
}
fn g<T>(x: T): T {
    #regalloc   #W
    const K = 1;
    return x + K;
}
#inline
fn il(a): i64 {
    #must_use   #W
    return a + 1;
}
fn b3(): i64 {
    var r = 0;
    #io   #W
}
fn nextfn(a, b, c): i64 { wr(); var s = a + b; return s + c; }
#pure
fn caller(): i64 { return nextfn(1, 2, 4); }
fn main(): i64 { nextfn(1, 2, 3); return b1() + b2() + g<i32>(1) + g<i64>(2) + il(1) + il(2) + b3() * 0 + caller() - 21; }
syscall(60, main());
EOF
cat > "$T/fx/body.want" <<'EOF'
warning:<source>:7:5: #must_use applies to a fn; in a fn body it is followed by var 'q' (line 8), so it is dropped
warning:<source>:9:5: #deprecated applies to a fn or a top-level var / const; in a fn body it is followed by a statement (line 10), so it is dropped
warning:<source>:11:5: #pure applies to a fn; in a fn body it is followed by a statement (line 12), so it is dropped
warning:<source>:11:11: #io applies to a fn; in a fn body it is followed by a statement (line 12), so it is dropped
warning:<source>:13:9: #alloc applies to a fn; in a fn body it is followed by the end of its block (line 14), so it is dropped
warning:<source>:15:5: #naked applies to a fn; in a fn body it is followed by a statement (line 16), so it is dropped
warning:<source>:20:9: #inline applies to a fn; in a fn body it is followed by a statement (line 21), so it is dropped
warning:<source>:26:5: #regalloc applies to a fn; in a fn body it is followed by const 'K' (line 27), so it is dropped
warning:<source>:32:5: #must_use applies to a fn; in a fn body it is followed by a statement (line 33), so it is dropped
warning:<source>:37:5: #io applies to a fn; in a fn body it is followed by the end of its block (line 38), so it is dropped
EOF
d9 body

cat > "$T/fx/blocks.cyr" <<'EOF'
# Top-level blocks (a block scopes its vars like a fn body, 6.6.6): an attribute in one belongs to a fn the block
# defines, or is reported at its block's var, const or `}`; one before the whole statement passes over it to the next fn —
# in pass 1's walk (the `#pure` early() calls each fn before its definition) as in pass 2.
include "lib/syscalls.cyr"
#io
fn wr(): i64 { return 0; }
#pure
fn early(): i64 { return n1() + n2() + n3() + n4(); }
var zz = 1;
if (zz == 1) {
    #io   #W
    var bq = 2;
}
fn n1(): i64 { return 1; }
if (zz == 1) {
    #must_use   #W
    zz = 2;
}
fn n2(): i64 { return 2; }
while (zz < 2) {
    #deprecated("blk")   #W
}
fn n3(): i64 { return 3; }
#alloc
if (zz == 2) {
    var inner = 1;
}
fn n4(): i64 { return 4; }
if (zz == 2) {
    #must_use
    fn bf(): i64 { return 5; }
    #pure #inline   #W2
}
#pure
fn c4(): i64 { return n4(); }
fn main(): i64 { n1(); bf(); return early() + c4() - 14 + zz - 2; }
if (zz == 2) {
    #deprecated("blk const")   #W
    const BK = 1;
    #io   #W
    const BJ = 0;
    zz = zz + BK - 1 + BJ;
}
syscall(60, main());
EOF
cat > "$T/fx/blocks.want" <<'EOF'
warning:<source>:8:50: #pure fn calls #alloc fn 'n4'
warning:<source>:11:5: #io applies to a fn; it is followed by var 'bq' (line 12), so it is dropped
warning:<source>:16:5: #must_use applies to a fn; it is followed by the end of its block (line 18), so it is dropped
warning:<source>:21:5: #deprecated applies to a fn or a top-level var / const; it is followed by the end of its block (line 22), so it is dropped
warning:<source>:32:5: #pure applies to a fn; it is followed by the end of its block (line 33), so it is dropped
warning:<source>:32:11: #inline applies to a fn; it is followed by the end of its block (line 33), so it is dropped
warning:<source>:35:26: #pure fn calls #alloc fn 'n4'
warning:<source>:36:26: #must_use result of 'bf' is discarded
warning:<source>:38:5: #deprecated applies to a fn or a top-level var / const; it is followed by const 'BK' (line 39), so it is dropped
warning:<source>:40:5: #io applies to a fn; it is followed by const 'BJ' (line 41), so it is dropped
EOF
d9 blocks

cat > "$T/fx/impl.cyr" <<'EOF'
# An attribute before an `impl` is no method's (6.7.20's D11): reported at the attribute and dropped, in pass 2 and in
# pass 1's walk (early() calls the methods ahead of their definitions; a leaked #io / #alloc / #deprecated warns
# there), for an inherent and a trait impl, over `pub` / `public` and `#assert`; a method's OWN attribute, inside the
# body, is still that method's (a2, k2, g2). One before an impl body's `}` is reported (it reached the next fn, or a
# trait default the impl inherits).
include "lib/syscalls.cyr"
#io
fn wr(): i64 { return 0; }
struct P { x; }
trait Tr { fn r(self): i64; fn d(self): i64 { return 7; } }
#pure
fn early(p: *P): i64 { return p.a1() + p.a2() + p.k1() + p.k2() + p.g1() + nextfn(); }
#must_use   #W
impl Tr for P {
    fn r(self): i64 { return 1; }
    #deprecated("end")   #W
}
#io   #W
pub impl P {
    fn a1(self): i64 { return 2; }
    #io
    fn a2(self): i64 { return 3; }
}
#deprecated("not k1's")   #W
public impl P {
    fn k1(self): i64 { return 4; }
    #deprecated("k2's own")
    fn k2(self): i64 { return 5; }
}
#pure   #W
impl P {
    fn pu(self): i64 { return wr() + 1; }
}
#naked   #W
#assert 1 == 1;
impl P {
    fn nk(self): i64 { var s = self.x + 1; return s; }
}
#inline   #W
impl P {
    fn il(self): i64 { return self.x + 2; }
}
#regalloc   #W
impl P {
    fn ra(self, a, b): i64 { var t = a * b; return t + self.x; }
}
#alloc   #W
impl P {
    fn g1(self): i64 { return 0; }
    #must_use
    fn g2(self): i64 { return 6; }
}
impl P {
    fn m(self): i64 { return 2; }
    #io   #W
}
fn nextfn(): i64 { return 1; }
#pure
fn c(p: *P): i64 { return p.m() + p.r() + p.a1() + p.g1() + nextfn(); }
fn main(): i64 {
    var p = P { 1 };
    p.r(); p.d(); p.m(); p.k1(); p.k2(); p.g2(); nextfn();
    return c(&p) + p.d() + early(&p) + p.pu() + p.nk() + p.il() + p.ra(2, 3) - 41;
}
syscall(60, main());
EOF
cat > "$T/fx/impl.want" <<'EOF'
warning:<source>:12:47: #pure fn calls #io fn 'P.a2'
warning:<source>:12:60: 'P.k2' is deprecated: k2's own
warning:<source>:13:1: #must_use applies to a fn; it is followed by impl 'Tr for P' (line 14), so it is dropped
warning:<source>:16:5: #deprecated applies to a fn or a top-level var / const; it is followed by the end of the impl body (line 17), so it is dropped
warning:<source>:18:1: #io applies to a fn; it is followed by impl 'P' (line 19), so it is dropped
warning:<source>:24:1: #deprecated applies to a fn or a top-level var / const; it is followed by impl 'P' (line 25), so it is dropped
warning:<source>:30:1: #pure applies to a fn; it is followed by impl 'P' (line 31), so it is dropped
warning:<source>:34:1: #naked applies to a fn; it is followed by impl 'P' (line 36), so it is dropped
warning:<source>:39:1: #inline applies to a fn; it is followed by impl 'P' (line 40), so it is dropped
warning:<source>:43:1: #regalloc applies to a fn; it is followed by impl 'P' (line 44), so it is dropped
warning:<source>:47:1: #alloc applies to a fn; it is followed by impl 'P' (line 48), so it is dropped
warning:<source>:55:5: #io applies to a fn; it is followed by the end of the impl body (line 56), so it is dropped
warning:<source>:62:36: 'P.k2' is deprecated: k2's own
warning:<source>:62:48: #must_use result of 'P.g2' is discarded
EOF
d9 impl

cat > "$T/fx/eof.cyr" <<'EOF'
# An attribute with no fn after it, at the end of the file (after a statement or not): reported, not silent.
include "lib/syscalls.cyr"
fn main(): i64 { return 0; }
#inline   #W
syscall(60, main());
#must_use   #W
#deprecated("tail")   #W
EOF
cat > "$T/fx/eof.want" <<'EOF'
warning:<source>:4:1: #inline applies to a fn; it is followed by the end of the file, so it is dropped
warning:<source>:6:1: #must_use applies to a fn; it is followed by the end of the file, so it is dropped
warning:<source>:7:1: #deprecated applies to a fn or a top-level var / const; it is followed by the end of the file, so it is dropped
EOF
d9 eof

cat > "$T/fx/pass1.cyr" <<'EOF'
# Pass 1 drops what pass 2 reports: each attribute below meets a declaration, a block's end or an impl body's end
# before the fn after it, and early() calls each of those fns BEFORE its definition — a pass-1 leak is a `#pure` or a
# deprecation report at early()'s line. One before an `impl` is no method's either (D11): not m7's / n7's, nor p7's.
include "lib/syscalls.cyr"
struct P { x; }
#pure
fn early(): i64 { return p1() + p2() + p3() + p4() + p5() + p6() + p7() + p8() + q3() + q6() + q7() + q8() + pe() + lp1() + lp2(); }
#io   #W
var V1 = 1;
fn p1(): i64 { return 1; }
#alloc   #W
const C2 = 2;
fn p2(): i64 { return 2; }
#io   #W
struct S3 { a; }
fn p3(): i64 { return 3; }
#deprecated("q3")   #W
enum E3 { E3_A = 1; }
fn q3(): i64 { return 3; }
#alloc   #W
union U4 { a; b; }
fn p4(): i64 { return 4; }
#io   #W
enum E5 { E5_A = 1; }
fn p5(): i64 { return 5; }
#io   #W
trait T6 { fn t6(self): i64; }
fn p6(): i64 { return 6; }
#deprecated("q6")   #W
trait T7 { fn t7(self): i64; }
fn q6(): i64 { return 6; }
#alloc   #W
impl P { fn m7(self): i64 { return 7; } }
fn p7(): i64 { return 7; }
#deprecated("q7")   #W
impl P { fn n7(self): i64 { return 7; } }
fn q7(): i64 { return 7; }
#io   #W
use mm.f8;
fn p8(): i64 { return 8; }
#deprecated("q8")   #W
use mm.g8;
fn q8(): i64 { return 8; }
impl P {
    fn m9(self): i64 { return 9; }
    #io   #W
}
fn pe(): i64 { return 9; }
var zz = 0;
zz = zz + 1;
#io   #W
var LV = 1;
fn lp1(): i64 { return 1; }
#alloc   #W
const LC = 2;
fn lp2(): i64 { return 2; }
syscall(60, early() - 72 + zz - 1);
EOF
cat > "$T/fx/pass1.want" <<'EOF'
warning:<source>:8:1: #io applies to a fn; it is followed by var 'V1' (line 9), so it is dropped
warning:<source>:11:1: #alloc applies to a fn; it is followed by const 'C2' (line 12), so it is dropped
warning:<source>:14:1: #io applies to a fn; it is followed by struct 'S3' (line 15), so it is dropped
warning:<source>:17:1: #deprecated applies to a fn or a top-level var / const; it is followed by enum 'E3' (line 18), so it is dropped
warning:<source>:20:1: #alloc applies to a fn; it is followed by union 'U4' (line 21), so it is dropped
warning:<source>:23:1: #io applies to a fn; it is followed by enum 'E5' (line 24), so it is dropped
warning:<source>:26:1: #io applies to a fn; it is followed by trait 'T6' (line 27), so it is dropped
warning:<source>:29:1: #deprecated applies to a fn or a top-level var / const; it is followed by trait 'T7' (line 30), so it is dropped
warning:<source>:32:1: #alloc applies to a fn; it is followed by impl 'P' (line 33), so it is dropped
warning:<source>:35:1: #deprecated applies to a fn or a top-level var / const; it is followed by impl 'P' (line 36), so it is dropped
warning:<source>:38:1: #io applies to a fn; it is followed by use 'mm.f8' (line 39), so it is dropped
warning:<source>:41:1: #deprecated applies to a fn or a top-level var / const; it is followed by use 'mm.g8' (line 42), so it is dropped
warning:<source>:46:5: #io applies to a fn; it is followed by the end of the impl body (line 47), so it is dropped
warning:<source>:51:1: #io applies to a fn; it is followed by var 'LV' (line 52), so it is dropped
warning:<source>:54:1: #alloc applies to a fn; it is followed by const 'LC' (line 55), so it is dropped
EOF
d9 pass1

# The filed repro verbatim (issues/repros/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.cyr): its
# `#deprecated` is OLD_V's (6.7.20's D2, deprecated_every_read_path.sh), its `#must_use` is reported at the attribute
# and `f();` warns nothing; the program exits 0.
cat > "$T/fx/repro.cyr" <<'EOF'
# Repro: 2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.md
#
# `#deprecated` written before a `var` does not mark the var, and is not refused: the pending
# attribute rides on to the next fn, here `helper`, which nothing marked. `#must_use` does the same.
#
#   cd docs/development/issues/repros
#   cyrius build 2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.cyr /tmp/aav
#
# While the issue is open the build prints
#   warning: ... 'helper' is deprecated: use NEW_V
#   warning: ... #must_use result of 'f' is discarded
# and says OK; `cyrius lint` on this file reports 0 warnings. Once fixed, the build refuses at
# each attribute (or, under proposals/2026-11-09-deprecated-constants.md, warns at the read of
# OLD_V and nowhere else).
#
# Filed with docs/development/issues/archived/2026-11-09-an-attribute-before-a-var-attaches-to-the-next-fn.md.
# Found by taar 0.9.1, deprecating its renamed constants (taar ADR 0002).

#deprecated("use NEW_V")
var OLD_V = 7;
var NEW_V = 7;

# An unrelated helper. Nothing marks it.
fn helper(): i64 { return 7; }

#must_use
var X = 1;

# Another unrelated fn. Nothing marks it either.
fn f(): i64 { return 1; }

fn main(): i64 {
    f();
    return OLD_V - helper() + X - 1 + NEW_V - 7;
}

var r = main();
syscall(60, r);
EOF
cat > "$T/fx/repro.want" <<'EOF'
warning:<source>:26:1: #must_use applies to a fn; it is followed by var 'X' (line 27), so it is dropped
warning:<source>:34:12: 'OLD_V' is deprecated: use NEW_V
EOF
for c in $COMPILERS; do
    crc=0; "$T/$c" < "$T/fx/repro.cyr" > "$T/r.bin" 2> "$T/r.err" || crc=$?
    wrote=1; drv_wrote "$c" "$crc" "$T/r.bin" "$T/r.err" "D9 filed repro [$c]: the image" || wrote=0
    { grep -v '^note' "$T/r.err" || true; } > "$T/r.got"
    if [ "$wrote" = 1 ] && cmp -s "$T/r.got" "$T/fx/repro.want"; then pass=$((pass + 1))
    else echo "  FAIL: D9 filed repro [$c]: rc $crc:"; diff "$T/r.got" "$T/fx/repro.want" | head -4 | sed 's/^/      /'; fail=$((fail + 1))
    fi
done
# The run: a failed compile leaves an empty file, which a shell runs as an empty script (exit 0) — never run it.
crc=0; "$T/x86" < "$T/fx/repro.cyr" > "$T/r.bin" 2> /dev/null || crc=$?
rrc=0
if [ "$crc" -ne 0 ] || [ ! -s "$T/r.bin" ]; then rrc="no binary (compile rc $crc)"
else chmod +x "$T/r.bin"; "$T/r.bin" > /dev/null 2>&1 || rrc=$?
fi
if [ "$rrc" = 0 ]; then pass=$((pass + 1)); else echo "  FAIL: D9 filed repro: the x86 program exits $rrc, want 0"; fail=$((fail + 1)); fi

# D11's repro verbatim (the 6.7.20 dprop review's blocked item, `blocked_impl_attr_p26.cyr`; the user, 2026-12-13):
# through 6.7.19 m was #naked and the build failed ("return is not allowed in a #naked fn");
# now the attribute is reported at its token and dropped, m keeps its frame and the program exits 0 — and under
# --strict the report is an error with its excerpt and no binary. Every compiler.
cat > "$T/fx/d11.cyr" <<'EOF'
struct P { a; }
#naked
impl P {
    fn m(self): i64 { return 1; }
}
fn main(): i64 { var p = P { a: 1 }; return p.m() - 1; }
syscall(60, main());
EOF
printf '%s\n' "warning:<source>:2:1: #naked applies to a fn; it is followed by impl 'P' (line 3), so it is dropped" > "$T/fx/d11.want"
printf '%s\n%s\n%s\n' "error:<source>:2:1: #naked applies to a fn; it is followed by impl 'P' (line 3), and --strict refuses an attribute no fn takes" \
    "    #naked" "    ^" > "$T/fx/d11.strict"
for c in $COMPILERS; do
    crc=0; "$T/$c" < "$T/fx/d11.cyr" > "$T/r.bin" 2> "$T/r.err" || crc=$?
    wrote=1; drv_wrote "$c" "$crc" "$T/r.bin" "$T/r.err" "D11 repro [$c]: the image" || wrote=0
    { grep -v '^note' "$T/r.err" || true; } > "$T/r.got"
    if [ "$wrote" = 1 ] && cmp -s "$T/r.got" "$T/fx/d11.want"; then pass=$((pass + 1))
    else echo "  FAIL: D11 repro [$c]: rc $crc:"; diff "$T/r.got" "$T/fx/d11.want" | head -4 | sed 's/^/      /'; fail=$((fail + 1))
    fi
    src=0; "$T/$c" --strict < "$T/fx/d11.cyr" > "$T/s.bin" 2> "$T/s.err" || src=$?
    { grep -v '^note' "$T/s.err" || true; } > "$T/s.got"
    if [ "$src" -ne 0 ] && [ ! -s "$T/s.bin" ] && cmp -s "$T/s.got" "$T/fx/d11.strict"; then pass=$((pass + 1))
    else echo "  FAIL: D11 repro --strict [$c]: rc $src, $(wc -c < "$T/s.bin") output bytes:"; diff "$T/s.got" "$T/fx/d11.strict" | head -4 | sed 's/^/      /'; fail=$((fail + 1))
    fi
done
# The run: a failed compile leaves an empty file, which a shell runs as an empty script (exit 0) — never run it.
crc=0; "$T/x86" < "$T/fx/d11.cyr" > "$T/r.bin" 2> /dev/null || crc=$?
rrc=0
if [ "$crc" -ne 0 ] || [ ! -s "$T/r.bin" ]; then rrc="no binary (compile rc $crc)"
else chmod +x "$T/r.bin"; "$T/r.bin" > /dev/null 2>&1 || rrc=$?
fi
if [ "$rrc" = 0 ]; then pass=$((pass + 1)); else echo "  FAIL: D11 repro: the x86 program exits $rrc, want 0"; fail=$((fail + 1)); fi
# D11's remedy, the control (the 6.7.20 pdecl review): `#naked` written on the method, INSIDE the impl body, is that
# method's. Through 6.7.19 a `#naked` BEFORE the impl reached a first method whose asm body ends in its own `ret` and
# it ran frameless; D11 drops that one with only the warning, the method gets a frame and its hand-written `ret`
# returns through the saved rbp (rc 139). Written on the method it compiles with no warning and returns 7 (x86: the
# asm is x86 bytes). Mutation q above.
cat > "$T/fx/nk_in.cyr" <<'EOF'
struct P { a; }
impl P {
    #naked
    fn m(self): i64 {
        asm {
            0x48; 0xC7; 0xC0; 0x07; 0x00; 0x00; 0x00;   # mov rax, 7
            0xC3;                                        # ret
        }
    }
}
fn main(): i64 { var p = P { a: 1 }; return p.m(); }
syscall(60, main());
EOF
crc=0; "$T/x86" < "$T/fx/nk_in.cyr" > "$T/k.bin" 2> "$T/k.err" || crc=$?
krc=0
if [ "$crc" -ne 0 ] || [ ! -s "$T/k.bin" ]; then krc="no binary (compile rc $crc)"
elif [ -n "$( { grep -v '^note' "$T/k.err" || true; } )" ]; then krc="a diagnostic: $( { grep -v '^note' "$T/k.err" || true; } | head -1)"
else chmod +x "$T/k.bin"; "$T/k.bin" > /dev/null 2>&1 || krc=$?
fi
if [ "$krc" = 7 ]; then pass=$((pass + 1)); else echo "  FAIL: D11 control: #naked on the method inside the impl body: $krc, want a clean compile and exit 7"; fail=$((fail + 1)); fi

# Refused declarations (x86; each refusal fails the build): an impl member that is not a fn (6.7.16), a struct after
# the first statement (6.7.14), and an impl after it or inside a top-level block — the attributes before each are
# reported too (a trait impl named `impl 'Tr for P'`), and reach neither the method after the member (main's discarded
# `p.m();`, early2()'s forward `#pure` call in pass 1) nor the fn after the struct (early()).
cat > "$T/fx/refused.cyr" <<'EOF'
include "lib/syscalls.cyr"
struct P { x; }
trait Tr { fn r(self): i64; }
#pure
fn early2(p: *P): i64 { return p.m(); }
impl P {
    #must_use #io
    var bad = 1;
    fn m(self): i64 { return 1; }
}
#pure
fn early(): i64 { return lz(); }
fn main(): i64 { var p = P { 1 }; p.m(); return early() + early2(&p) - 2; }
var zz = 0;
zz = zz + 1;
#io
struct LS { a; }
fn lz(): i64 { return 1; }
#must_use
impl Tr for P { fn r(self): i64 { return 1; } }
if (zz == 1) {
    #inline
    impl P { fn q(self): i64 { return 1; } }
}
syscall(60, main());
EOF
cat > "$T/fx/refused.want" <<'EOF'
warning:<source>:7:5: #must_use applies to a fn; it is followed by var 'bad' (line 8), so it is dropped
warning:<source>:7:15: #io applies to a fn; it is followed by var 'bad' (line 8), so it is dropped
error:<source>:8:5: an impl body holds only `fn` definitions - in impl 'P'
        var bad = 1;
        ^
warning:<source>:16:1: #io applies to a fn; it is followed by struct 'LS' (line 17), so it is dropped
error:<source>:17:1: a `struct` declaration must come before the first top-level statement (line 15)
    struct LS { a; }
    ^
warning:<source>:19:1: #must_use applies to a fn; it is followed by impl 'Tr for P' (line 20), so it is dropped
error:<source>:20:1: an `impl` declaration must come before the first top-level statement (line 15)
    impl Tr for P { fn r(self): i64 { return 1; } }
    ^
warning:<source>:22:5: #inline applies to a fn; it is followed by impl 'P' (line 23), so it is dropped
error:<source>:23:5: an `impl` declaration belongs to the declaration section at top level, not inside a block
        impl P { fn q(self): i64 { return 1; } }
        ^
EOF
crc=0; "$T/x86" < "$T/fx/refused.cyr" > "$T/m.bin" 2> "$T/m.err" || crc=$?
{ grep -v '^note' "$T/m.err" || true; } > "$T/m.got"
if [ "$crc" -ne 0 ] && cmp -s "$T/m.got" "$T/fx/refused.want"; then pass=$((pass + 1))
else echo "  FAIL: D9 refused declarations: rc $crc:"; diff "$T/m.got" "$T/fx/refused.want" | head -4 | sed 's/^/      /'; fail=$((fail + 1))
fi

# ── E. 6.8.4: a `#naked` fn has no byte before its body, in every image this tree writes ──
# Each body opens with a mark, and every mark must lie as far from its fn's address (CYRIUS_SYMS) as nkraw's does. The
# struct returned and the vector parameters are the two stores that went into the caller's frame.
cat > "$T/fx/nk_mark.cyr" <<'EOF'
struct P3 { a: i64; b: i64; c: i64; }
#naked
fn nkraw<T>(x: T): i64 { asm { 0x4E; 0x4B; 0x4D; 0x52; 0x4B; 0x30; 0x21; 0x21; } }
#naked
fn nkret<T>(x: i64): T { asm { 0x4E; 0x4B; 0x4D; 0x52; 0x4B; 0x31; 0x21; 0x21; } }
#naked
fn nkpl(): P3 { asm { 0x4E; 0x4B; 0x4D; 0x52; 0x4B; 0x32; 0x21; 0x21; } }
#naked
fn nkv2(n, v: f64v2): i64 { asm { 0x4E; 0x4B; 0x4D; 0x52; 0x4B; 0x33; 0x21; 0x21; } }
#naked
fn nkv4(v: f64v4): i64 { asm { 0x4E; 0x4B; 0x4D; 0x52; 0x4B; 0x34; 0x21; 0x21; } }
struct Bx { v: i64; }
impl Bx {
    #naked
    fn nkm<T>(self, x: T): i64 { asm { 0x4E; 0x4B; 0x4D; 0x52; 0x4B; 0x35; 0x21; 0x21; } }
}
fn makes(x): i64 {
    var b: Bx = Bx { 1 };
    var p: P3 = nkret<P3>(x);
    return nkraw<i8>(x) + nkraw<P3>(p) + b.nkm<i16>(x);
}
syscall(60, makes(1));
EOF
for f in $(drivers target!=cyx); do
    erc=0; drv_emit "$f" "$T" || erc=$?
    if [ "$erc" = 77 ]; then echo "  SKIP (named): E offsets [$f]: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); continue; fi
    rm -f "$T/nk.syms"
    crc=0; CYRIUS_SYMS="$T/nk.syms" "$T/$f.emit" < "$T/fx/nk_mark.cyr" > "$T/nk.bin" 2> "$T/nk.err" || crc=$?
    { grep ' \(Bx_\)\{0,1\}nk' "$T/nk.syms" 2> /dev/null || true; } | sort > "$T/nk.at"
    { LC_ALL=C grep -abo 'NKMRK[0-5]!!' "$T/nk.bin" || true; } | sort -n > "$T/nk.marks"
    while read -r nka nkfn && IFS=: read -r nko _ <&3; do
        echo "$nkfn $((nko - 0x$nka))"
    done < "$T/nk.at" 3< "$T/nk.marks" > "$T/nk.off"
    nk0=$(sed -n 's/^nkraw //p' "$T/nk.off")
    nkbad=$(awk -v z="$nk0" '$2 != z { printf " %s(%+d)", $1, $2 - z }' "$T/nk.off")
    nkn=$(wc -l < "$T/nk.off")
    if [ "$crc" = 0 ] && [ "$nkn" = 10 ] && [ "$(wc -l < "$T/nk.marks")" = 10 ] && [ -z "$nkbad" ]; then pass=$((pass + 1))
    else echo "  FAIL: E bytes before a #naked body [$f]: compile rc $crc, $nkn of 10 bodies found, off by:$nkbad"; fail=$((fail + 1)); fi
done

# ── F. 6.8.4: `#naked` on a generic fn is its instances' (the header) ──
# nk_body <driver> <n>: what a body that returns its argument n is there: an `asm` of the target's own bytes (each 5 or
# more long, so a redefinition can be redirected), or cyrius on cx, which has no `#naked`
nk_body() {
    case "$(drv "$1" target)/$2" in
        elf-x86_64/1) echo 'asm { 0x48; 0x89; 0xF8; 0xC3; 0x90; }' ;;
        elf-x86_64/2) echo 'asm { 0x48; 0x89; 0xF0; 0xC3; 0x90; }' ;;
        pe-x86_64/1) echo 'asm { 0x48; 0x89; 0xC8; 0xC3; 0x90; }' ;;
        pe-x86_64/2) echo 'asm { 0x48; 0x89; 0xD0; 0xC3; 0x90; }' ;;
        elf-aarch64/1) echo 'asm { 0xC0; 0x03; 0x5F; 0xD6; 0x1F; 0x20; 0x03; 0xD5; }' ;;
        elf-aarch64/2) echo 'asm { 0xE0; 0x03; 0x01; 0xAA; 0xC0; 0x03; 0x5F; 0xD6; }' ;;
        elf-riscv64/1) echo 'asm { 0x67; 0x80; 0x00; 0x00; 0x13; 0x00; 0x00; 0x00; }' ;;
        elf-riscv64/2) echo 'asm { 0x13; 0x85; 0x05; 0x00; 0x67; 0x80; 0x00; 0x00; }' ;;
        cyx/*) echo 'return x;' ;;
    esac
}
# The drivers whose programs this box runs (the Macs': section E's offsets, and tests/tcyr/crossos/ on the machines).
NKRUN=""
for f in main $(drivers here!=none driver!=main); do
    [ -x "$T/$f" ] || [ "$f" = main ] || continue   # named above
    if drv_leg "$f" "$T"; then NKRUN="$NKRUN $f"
    else echo "  SKIP (named): section F's runs on $f: $DRV_WHY"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1)); fi
done
# A framed instance may loop for ever (aarch64, riscv64); the first PE waits for wine to make the prefix.
nk_secs() { if [ "$(drv "$1" runs)" = wine ]; then echo 90; else echo 10; fi; }
# nk_run <row> <want exit code> <want stderr, notes aside, or -> [ENV=value...]: the fixture on stdin, @1@ / @2@ the
# bodies, compiled with no diagnostic but the want's and run
nk_run() {
    nkrow=$1; nkrc=$2; nkwant=$3; shift 3
    cat > "$T/fx/nk.in"
    for nkd in $NKRUN; do
        sed -e "s/@1@/$(nk_body "$nkd" 1)/g" -e "s/@2@/$(nk_body "$nkd" 2)/g" "$T/fx/nk.in" > "$T/fx/nk.cyr"
        crc=0; env "$@" "$T/$nkd" < "$T/fx/nk.cyr" > "$T/nk.bin" 2> "$T/nk.err" || crc=$?
        nkgot=0
        { grep '^error\|^warning' "$T/nk.err" || true; } > "$T/nk.got"
        if [ "$nkwant" = - ]; then : > "$T/nk.want"; else printf '%s\n' "$nkwant" > "$T/nk.want"; fi
        if [ "$crc" -ne 0 ] || [ ! -s "$T/nk.bin" ]; then nkgot="no binary (compile rc $crc: $(grep -m1 '^error' "$T/nk.err" || true))"
        elif ! cmp -s "$T/nk.got" "$T/nk.want"; then nkgot="a diagnostic: $(diff "$T/nk.got" "$T/nk.want" | sed -n 2p)"
        else ( ulimit -c 0; DRV_TIMEOUT=$(nk_secs "$nkd") drv_run "$nkd" "$T" "$T/nk.bin" ) > "$T/nk.out" 2>&1 || nkgot=$?
        fi
        if [ "$nkgot" = "$nkrc" ]; then pass=$((pass + 1))
        else echo "  FAIL: F $nkrow [$nkd]: $nkgot, want exit $nkrc"; fail=$((fail + 1)); fi
    done
}

# F1. The report's program, verbatim, with each target's own `ret`.
for nkd in $NKRUN; do
    case $(drv "$nkd" target) in
        *-x86_64) nkb='0x90; 0xC3;' ;; elf-aarch64) nkb='0xC0; 0x03; 0x5F; 0xD6;' ;;
        elf-riscv64) nkb='0x67; 0x80; 0x00; 0x00;' ;; *) continue ;;
    esac
    for nkt in '<T>' ''; do
        nka=''; nkp='x'; if [ -n "$nkt" ]; then nka='<i8>'; nkp='x: T'; fi
        printf '#naked\nfn raw%s(%s): i64 { asm { %s } }\nfn live(x): i64 { return raw%s(x) + 2; }\nfn after(x): i64 { return x; }\nsyscall(60, live(40) + after(0));\n' \
            "$nkt" "$nkp" "$nkb" "$nka" > "$T/fx/nk1.cyr"
        crc=0; "$T/$nkd" < "$T/fx/nk1.cyr" > "$T/nk.bin" 2> /dev/null || crc=$?
        nkgot=0
        if [ "$crc" -ne 0 ] || [ ! -s "$T/nk.bin" ]; then nkgot="no binary (compile rc $crc)"
        else ( ulimit -c 0; DRV_TIMEOUT=$(nk_secs "$nkd") drv_run "$nkd" "$T" "$T/nk.bin" ) > /dev/null 2>&1 || nkgot=$?; fi
        if [ "$nkgot" = 42 ]; then pass=$((pass + 1))
        else echo "  FAIL: F report [$nkd]: raw$nkt called as raw$nka(40) + 2: $nkgot, want exit 42"; fail=$((fail + 1)); fi
    done
done

# F2. Every way to an instance: above the template and below it, at several types, a method, from a generic's body, two
# type parameters; and in each mode that treats a `#naked` fn by name.
cat > "$T/fx/nk_ways.in" <<'EOF'
fn above(x): i64 { return raw<i16>(x) + 1; }
#naked
fn raw<T>(x: T): i64 { @1@ }
struct Bx { v: i64; w: i64; }
impl Bx {
    #naked
    fn sec<T>(self, x: T): i64 { @2@ }
}
#naked
fn two<T, U>(y: T, x: U): i64 { @2@ }
fn outer<U>(x: U): i64 { var k = 1; return raw<U>(x) + k; }
fn below(x): i64 { return raw<i8>(x) + raw<i32>(1) + raw<f64>(x); }
fn meth(x): i64 { var b: Bx = Bx { 7, 8 }; return b.sec<i8>(x) + b.v - b.w; }
fn all(x): i64 { return above(x) * 1 + below(x) * 2 + meth(x) * 3 + outer<i8>(x) * 4 + outer<i32>(x) * 5 + two<i8, i16>(9, x) * 6; }
syscall(60, all(3));
EOF
# 4 + 2 * 7 + 3 * 2 + 4 * 4 + 5 * 4 + 6 * 3
nk_run "ways to an instance" 78 - < "$T/fx/nk_ways.in"
nk_run "ways to an instance, CYRIUS_DCE=1" 78 - CYRIUS_DCE=1 < "$T/fx/nk_ways.in"
nk_run "ways to an instance, CYRIUS_BOUNDS=1" 78 - CYRIUS_BOUNDS=1 < "$T/fx/nk_ways.in"
nk_run "ways to an instance, no register picker" 78 - CYRIUS_REGALLOC_AUTO_CAP=0 < "$T/fx/nk_ways.in"
NKRUN_ALL=$NKRUN
for nkd in $NKRUN_ALL; do   # the coverage mode lists an instance as `-`, never as a count (cx counts it)
    NKRUN=$nkd
    rm -f "$T/nk.cov"
    nk_run "ways to an instance, coverage" 78 - CYRIUS_COVERAGE=1 "CYRIUS_COVERAGE_FILE=$T/nk.cov" < "$T/fx/nk_ways.in"
    nkc=$(grep -c '^- <source>:[0-9]* \(raw\$i8\|raw\$i16\|raw\$i32\|raw\$f64\|Bx_sec\$i8\|two\$.*\)$' "$T/nk.cov" 2> /dev/null || true)
    nkw=6; if [ "$(drv "$nkd" target)" = cyx ]; then nkw=0; fi
    if [ "$nkc" = "$nkw" ]; then pass=$((pass + 1))
    else echo "  FAIL: F coverage [$nkd]: $nkc instances listed as not instrumented, want $nkw:"; sed 's/^/      /' "$T/nk.cov"; fail=$((fail + 1)); fi
done
NKRUN=$NKRUN_ALL

# F3. Whose attribute it is.
nk_run "over a statement, then the generic" 42 - <<'EOF'
var g = 0;
fn up(x): i64 { return raw<i16>(x) + 1; }
#naked
g = 1;
fn raw<T>(x: T): i64 { @1@ }
fn dn(x): i64 { return raw<i8>(x) + g; }
syscall(60, up(20) + dn(20));
EOF
nk_run "a generic in a top-level block" 42 - <<'EOF'
fn up(x): i64 { return raw<i16>(x) + 1; }
if (1 == 1) {
    #naked
    fn raw<T>(x: T): i64 { @1@ }
}
fn dn(x): i64 { return raw<i8>(x) + 1; }
syscall(60, up(20) + dn(20));
EOF
nk_run "waiting for the next fn while a plain generic's instance is made" 42 - <<'EOF'
var g = 0;
fn idv<T>(x: T): i64 { var k = x; return k; }
#naked
g = idv<i8>(40);
fn raw(x): i64 { @1@ }
fn dn(x): i64 { return raw(x) + 2; }
syscall(60, dn(g));
EOF
nk_run "the fn after a statement that made an instance" 42 - <<'EOF'
var g = 0;
#naked
fn raw<T>(x: T): i64 { @1@ }
g = raw<i8>(20);
fn fr(x): i64 { var k = x; var m = k + 2; return k + m; }
syscall(60, fr(g));
EOF
nk_run "a plain generic below a #naked one" 42 - <<'EOF'
fn up(x): i64 { return raw<i8>(x) + pl<i8>(x); }
#naked
fn raw<T>(x: T): i64 { @1@ }
fn pl<T>(x: T): i64 { var k = x; return k + 1; }
syscall(60, up(20) + pl<i16>(0));
EOF
nk_run "dropped at its block's end" 42 "warning:<source>:3:5: #naked applies to a fn; it is followed by the end of its block (line 4), so it is dropped" <<'EOF'
fn up(x): i64 { return pl<i16>(x) + 1; }
if (1 == 1) {
    #naked
}
fn pl<T>(x: T): i64 { var k = x; return k; }
fn dn(x): i64 { return pl<i8>(x) + 1; }
syscall(60, up(20) + dn(20));
EOF
nk_run "dropped at a declaration" 42 "warning:<source>:2:1: #naked applies to a fn; it is followed by var 'v' (line 3), so it is dropped" <<'EOF'
fn up(x): i64 { return pl<i16>(x) + 1; }
#naked
var v = 1;
fn pl<T>(x: T): i64 { var k = x; return k; }
fn dn(x): i64 { return pl<i8>(x) + v; }
syscall(60, up(20) + dn(20));
EOF
# A name's last definition is every call's: the attribute is that one's.
nk_run "a redefinition without it" 42 "warning:<source>:4:1: duplicate fn 'raw' (last definition wins; first defined in <source>)" <<'EOF'
fn up(x): i64 { return raw<i16>(x); }
#naked
fn raw<T>(x: T): i64 { @1@ }
fn raw<T>(x: T): i64 { var k = x; return k + 1; }
fn dn(x): i64 { return raw<i8>(x); }
syscall(60, up(20) + dn(20));
EOF
nk_run "a redefinition with it" 42 "warning:<source>:4:1: duplicate fn 'raw' (last definition wins; first defined in <source>)" <<'EOF'
fn up(x): i64 { return raw<i16>(x); }
fn raw<T>(x: T): i64 { var k = x; return k + 1; }
#naked
fn raw<T>(x: T): i64 { @1@ }
fn dn(x): i64 { return raw<i8>(x) + 1; }
syscall(60, up(20) + dn(20) + 1);
EOF

# F4. What a #naked body may not hold is refused in an instance's too, once and at the template's line. The template's
# own body is not parsed here: it uses T as a struct, which i64 is not.
cat > "$T/fx/nk_chk.cyr" <<'EOF'
struct P3 { a: i64; b: i64; c: i64; }
struct P2 { a: i64; b: i64; }
var G3 = P3 { 1, 2, 3 };
var G2 = P2 { 1, 2 };
var A: i64[4];
fn sub2(a, b): i64 { return a - b; }
#naked
fn raw<T>(x: T): i64 {
    var k = x.a;
    defer { k = 1; }
    secret var z = 1;
    k = A[k];
    k = sub2(b: 1, a: 2);
    return 3;
}
syscall(60, raw<P3>(G3) + raw<P2>(G2));
EOF
cat > "$T/fx/nk_chk.want" <<'EOF'
error:<source>:9:5: var is not allowed in a #naked fn (it has no frame: the slot would be its caller's)
error:<source>:10:5: defer is not allowed in a #naked fn (it has no epilogue to run the block)
error:<source>:11:5: secret var is not allowed in a #naked fn (it has no epilogue to zeroise it)
error:<source>:12:10: the bounds check is a call, which a #naked fn cannot make - wrap the access in @unsafe { }
error:<source>:13:14: a reordered named call needs a frame: not inside #naked fn 'raw<P3>'
error:<source>:14:5: return is not allowed in a #naked fn (body must end in asm: iretq/eret)
EOF
crc=0; CYRIUS_BOUNDS=1 "$T/x86" < "$T/fx/nk_chk.cyr" > "$T/nk.bin" 2> "$T/nk.err" || crc=$?
{ grep '^error\|^warning' "$T/nk.err" || true; } > "$T/nk.got"
if [ "$crc" -ne 0 ] && [ ! -s "$T/nk.bin" ] && cmp -s "$T/nk.got" "$T/fx/nk_chk.want"; then pass=$((pass + 1))
else echo "  FAIL: F checks in an instance's body: rc $crc:"; diff "$T/nk.got" "$T/fx/nk_chk.want" | head -6 | sed 's/^/      /'; fail=$((fail + 1)); fi

# F5. Six parameters at most, of a plain fn and of a generic, at the list's `)`. The message says no more than that: it
# said "register-passed", and Windows passes the 5th and the 6th on the stack (tests/tcyr/crossos/
# naked_fn_argument_places.tcyr reads each).
for nkt in '' '<T>'; do
    nkp='a'; nkcol=26; if [ -n "$nkt" ]; then nkp='a: T'; nkcol=32; fi
    printf '#naked\nfn s%s(%s, b, c, d, e, f, g): i64 { asm { 0xC3; } }\nsyscall(60, 0);\n' "$nkt" "$nkp" > "$T/fx/nk7.cyr"
    crc=0; "$T/x86" < "$T/fx/nk7.cyr" > "$T/nk.bin" 2> "$T/nk.err" || crc=$?
    nkgot=$(grep '^error\|^warning' "$T/nk.err" || true)
    if [ "$crc" -ne 0 ] && [ ! -s "$T/nk.bin" ] && [ "$nkgot" = "error:<source>:2:$nkcol: a #naked fn can have at most 6 parameters" ]; then pass=$((pass + 1))
    else echo "  FAIL: F seven parameters, fn s$nkt: rc $crc: $nkgot"; fail=$((fail + 1)); fi
done

if [ "$fail" -ne 0 ]; then echo "FAIL attribute_lands_on_its_item: $fail failed, $pass passed"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: attribute_lands_on_its_item — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS attribute_lands_on_its_item: $pass rows — a pending attribute skips a generic instance; impl methods take every directive; #must_use and #pure checks reach the dot call; an attribute no fn takes — before an impl too (D11) — is reported at its token and dropped (D9); a #naked fn has no byte before its body, a generic's instance too, on [$COMPILERS]$DRV_NOTYET_SAID"
exit 0
