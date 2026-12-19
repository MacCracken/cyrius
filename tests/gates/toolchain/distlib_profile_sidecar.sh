#!/bin/sh
# v6.5.29 — `cyrius distlib <profile>` must EMIT a sidecar, scoped to that profile's own needs.
#
# TWO consumer filings, ONE defect. ranga (M5) reported header-only `.deps` for its
# `[lib.spectral]`/`[lib.hwaccel]` profiles; sit (v1.4.0) reported that `dist/sit-read.deps`
# never appeared at all and blamed `out_path`. Measured: `out_path` is innocent — the path
# derivation was always correct. The leaf SET was empty, so the `vec_len(req_leaves) > 0`
# guard wrote nothing, and the base sidecar sitting on disk from an earlier run is what the
# reporter then read as "overwritten with 38 leaves".
#
# ⛔ THE ROOT CAUSE IS TWO REASONABLE RULES THAT COMPOSE INTO A GUARANTEED-EMPTY FILE:
#   1. v6.5.10 unioned the declared `[deps] stdlib` into the sidecar — BASE ONLY, on the
#      grounds that a profile is a subset and unioning the whole declaration over-reports.
#   2. The toolchain's own guide says "includes are auto-prepended — source files only need
#      project includes", so a conforming project has NO stdlib include lines to scan.
# Rule 1 leaves profiles on include-scan inference; rule 2 guarantees that inference finds
# nothing. Anyone following the documented convention gets an empty profile sidecar.
#
# The fix keeps rule 1's INTENT and inverts its mechanism: union for profiles too, then PRUNE
# the union down to what the profile bundle actually references. Over-reporting is prevented
# by a positive filter instead of by withholding the leaves entirely.
#
# 6.6.10 (bite 15) — EVERY DECLARATION SPELLING, AT THE PRUNE AND AT THE VERIFY (axes 11-16).
# The prune and the verify loop's symbol attribution each matched column-0 `fn ` / `var `
# lines, so a leaf whose symbols are `#inline fn` or indented was invisible to BOTH: the
# profile sidecar came out with 0 leaves at rc 0 (measured), because the verify loop read the
# still-undefined symbol as "not stdlib" and moved on. A `pub fn` leaf was dropped by the
# prune and only rescued by the loop ("re-added 1 leaf(s)"). Both now use cbt/srcscan.cyr's
# reader (`_src_next` since 6.7.22). Axes 11-15: each leaf is kept BY THE PRUNE (no "re-added" line). Axis 16: a
# stdlib file whose braces do not balance (so the depth-0 reader cannot see past the skew)
# and that declares the missing symbol is a HARD ERROR naming the file, not a short sidecar.
# MUTATIONS (6.6.10, run by hand): the prune back on column-0 `fn `/`var ` → 11, 12, 13, 14,
# 15 FAIL; the attribution back on it → 11, 12 FAIL (0 leaves, rc 0); the unbalanced-file
# check removed (`raw == 0` → continue) → 16 FAIL.
#
# ⭐ 6.6.18 (D4, P4 option 2) — THE PRUNE AND THE UNION ARE GONE. The compile-verify fixpoint
# is the sidecar's only authority, so every axis here now reads "present / absent via the
# VERIFY": a profile gets exactly the leaves its own bundle leaves undefined (plus its kept
# includes), which is scoped by construction. Axes 9 and 11-15 asserted the leaf was kept BY
# THE PRUNE (no "re-added" line); with no prune that distinction is gone and the assertions
# are dropped — each leaf must simply be present, which is what a consumer needs. The
# `[deps] stdlib` line below is no longer an input to any sidecar (it still drives this
# package's own auto-prepend).
# 6.7.21 (test-suite pass B): the compiler under test failing to build what this gate stages (the CLI,
# cycc_aarch64) is a FAIL — it exited 77, so a broken compiler read as "could not run". CHANGELOG [6.7.21]
#
# 6.7.22 — axis 18: a leaf whose fn stands below `mod ml;`. The compiler names `ml_do` as undefined, the
# declared-name set held `do`, so the sidecar was written without the leaf at rc 0.
# mutant: bare_name cbt/commands/distlib/snapshot.cyr _distlib_reg_index "var sym = _src_sym(w);" => "var sym = str_new(fb + w.at, w.n);" -> "axis 18"
# axes 19-25: a leaf needed for a fn the compiler MAKES of what it declares, the same short sidecar at rc 0:
# a method (`Mq_m1` of `impl Mq`), a `#derive(accessors)` getter, setter and one below a `mod`, a codec, a
# trait's default body through an `impl` in another leaf; and a var below two `#ifdef` arms that share a
# brace. Axis 26: a name of that form no leaf defines (`Dq_nope`, a consumer's hook; `Dq_i64`, a type in a field's
# `*fn(i64, i64)`, 6.7.23) adds no leaf.
# mutant: no_method cbt/commands/distlib/snapshot.cyr _distlib_made_method "return _distlib_made(made, ty, \"_\", nm, n);" => "return 0;" -> "axis 19"
# mutant: no_derived cbt/commands/distlib/snapshot.cyr _distlib_reg_index "if (kd == SRC_DECL_STRUCT || kd == SRC_DECL_ENUM) {" => "if (kd < 0) {" -> "axis 20"
# mutant: no_setter cbt/commands/distlib/snapshot.cyr _distlib_snap_derived "            if (_distlib_made(made, ty, \"_set_\", b + p, e - p) != 0) { return 0 - 1; }" => "" -> "axis 21"
# mutant: bare_derive cbt/commands/distlib/snapshot.cyr _distlib_snap_derived "var ty = _src_mod_name(w, w.at, b + w.at, w.n);" => "var ty = str_new(b + w.at, w.n);" -> "axis 22"
# mutant: no_codec cbt/commands/distlib/snapshot.cyr _distlib_snap_derived "if ((dv & (SRC_DERIVE_SER | SRC_DERIVE_DE)) != 0) {" => "if (dv < 0) {" -> "axis 23"
# mutant: no_default cbt/commands/distlib/snapshot.cyr _distlib_reg_defaults "while (i < vec_len(impls)) {" => "while (i < 0) {" -> "axis 24"
# axes 27, 28: a trait's method by its qualified name, `Iq_Tq_t1` (a default body's) and `Qq_Rq_r1` (the impl's own):
# each is a name of its own, and a sidecar that needed one alone was short the same way.
# mutant: no_qualified cbt/commands/distlib/snapshot.cyr _distlib_made_method "if (str_len(tr) > 0) {" => "if (0 == 1) {" -> "axis 27"
# axes 29-33: a leaf needed for a const, a struct or an enum by its own name alone (`Eq2.EQ_A`): each was "no stdlib leaf
# defines them", rc 1; a const in a size and a type say so in words of their own, "unknown name" and "unknown type".
# Axis 34: a const the reader cannot see is the hard error of axis 16.
# Axis 35: a leaf needed for the bare name its `use ul.aliased;` binds was "no stdlib leaf defines them", rc 1.
# mutant: no_alias cbt/commands/distlib/snapshot.cyr _distlib_reg_index "if (_src_ids_add(made, fb + load64(u), load64(u + 8)) != 0) { return 0; }" => "" -> "axis 35"
# mutant: no_types cbt/commands/distlib/snapshot.cyr _distlib_snap_has "if (_src_ids_has(vec_get(_dl_snap_type, i), nm, n) == 1) { return 1; }" => "" -> "axis 29"
# mutant: no_const_words cbt/commands/distlib/all.cyr _distlib_collect_undefined "        elif (p + 14 < elen && memeq(errbuf + p, \"unknown name '\", 14) == 1) { m = 14; }\n" => "" -> "axis 30"
# mutant: no_type_words cbt/commands/distlib/all.cyr _distlib_collect_undefined "        elif (p + 14 < elen && memeq(errbuf + p, \"unknown type '\", 14) == 1) { m = 14; }\n" => "" -> "axis 31"
# mutant: no_lost_const cbt/srcscan.cyr _src_ids_add_decl_tokens "            if (e - p == 5) { if (memeq(buf + p, \"const\", 5) == 1) { kw = 1; } }\n" => "" -> "axis 34"
# mutant: no_pair cbt/srcscan.cyr _src_cond_note "    if (o == 0 || c.net == 0 || c.alt == 1) { return dep; }" => "    return dep;" -> "axis 25"
# mutant: type_is_field cbt/commands/distlib/snapshot.cyr _distlib_snap_derived "if (d == 0 && (" => "if (d < 99 && (" -> "axis 26"
# mutant: any_field cbt/commands/distlib/verify.cyr _distlib_symbol_owner "if (_distlib_snap_has(si, nm, nlen) == 0) { continue; }" => "if (_distlib_snap_has(si, nm, nlen) == 0 && (nlen != 7 || streq(raw, \"derleaf\") == 0)) { continue; }" -> "axis 26"
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
# 6.6.11 (K8): a candidate CLI / compiler can be tested — CYRIUS_BIN / CYCC, as every gate takes.
CLI=${CYRIUS_BIN:-"$ROOT/build/cyrius"}
[ -x "$CLI" ] || CLI="$HOME/.cyrius/bin/cyrius"
[ -x "$CLI" ] || { echo "SKIP: distlib_profile_sidecar: cyrius CLI missing"; exit 77; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: distlib_profile_sidecar: no compiler at $CC"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: distlib_profile_sidecar: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/pkg/src" "$W/pkg/lib" "$W/pkg/dist" "$W/home/bin"
# A hermetic CYRIUS_HOME needs BOTH bin/cycc and a real lib/: `_auto_deps()` resolves the
# manifest's [deps].stdlib out of CYRIUS_HOME/lib, and a home with only bin/ dies with
# `cannot find cyrius stdlib` — which would make every axis below pass vacuously on a
# package that never built. (Same trap test_runner_bounded.sh documents at its axis 4.)
# ⚠ The CLI resolves its tools from ITS OWN directory, so it is copied in too — run from
# build/, it used build/cycc and this home's bin/ was never read. 6.6.11 (K5): the sidecar
# verify compiles for every target, so bin/ also holds a cycc_aarch64 built from this tree.
cp "$CC" "$W/home/bin/cycc" && cp "$CLI" "$W/home/bin/cyrius" \
    && ( cd "$ROOT" && "$CC" < src/main_aarch64.cyr > "$W/home/bin/cycc_aarch64" 2>/dev/null ) \
    && chmod +x "$W/home/bin/cycc" "$W/home/bin/cyrius" "$W/home/bin/cycc_aarch64" \
    || { echo "FAIL: distlib_profile_sidecar: could not stage cycc + cycc_aarch64 into the fake home — the compiler under test did not build it"; exit 1; }
CLI="$W/home/bin/cyrius"
cp -R "$ROOT/lib" "$W/home/lib"
CYRIUS_HOME="$W/home"; export CYRIUS_HOME
cd "$W/pkg"

# Two leaves with DIFFERENT shapes:
#   dispatch.cyr  — a DISPATCHER: defines almost nothing itself, delegates to a name-prefixed
#                   private peer. This is `lib/syscalls.cyr`'s shape (8 KB, TWO top-level
#                   definitions, every `sys_*` wrapper in a per-arch peer).
#   plainleaf.cyr — an ordinary leaf that defines its own symbols.
cat > lib/dispatch_impl.cyr <<'EOF'
fn dispatch_do(x): i64 { return x + 1; }
EOF
cat > lib/dispatch.cyr <<'EOF'
include "lib/dispatch_impl.cyr"
include "lib/plainleaf.cyr"
var _dispatch_marker = 0;
EOF
cat > lib/plainleaf.cyr <<'EOF'
fn plainleaf_do(x): i64 { return x + 2; }
EOF
# heavy.cyr is the `tls_native` SHAPE: it includes a COMMON, non-prefixed leaf
# (`plainleaf`) alongside its own symbols. The profile bundle references plainleaf's symbol
# but never heavy's. This is the shape that made an unguarded peer recursion keep
# `tls_native` in sit's read profile — the leaf the profile exists to drop.
cat > lib/heavy.cyr <<'EOF'
include "lib/plainleaf.cyr"
fn heavy_do(x): i64 { return x + 9; }
EOF

cat > src/a.cyr <<'EOF'
fn a_one(): i64 { return dispatch_do(1) + plainleaf_do(2); }
EOF
cat > src/b.cyr <<'EOF'
fn b_two(): i64 { return heavy_do(2); }
EOF
# c.cyr references NO leaf at all — its profile's pruned set is legitimately EMPTY, which is
# the only shape that exercises the always-write rule.
cat > src/c.cyr <<'EOF'
fn c_three(): i64 { return 3; }
EOF
# 6.6.9 (vani filing) — ONLY CODE IS A REFERENCE. Each of these names `heavy_do` (or its leaf)
# in a different way, and only two of them are code:
#   d.cyr  — `heavy_do` in a `#` comment AND in a string literal: NOT a reference;
#   e.cyr  — a char literal '"' BEFORE a real call: a blanker that took strings before chars
#            would read '"' as a string opening and blank the call after it — so the call must
#            still keep `heavy` (anti-vacuous for d.cyr: blanking everything passes it);
#   f.cyr  — an `include "lib/heavy.cyr"` line and no call: the bundle KEEPS that line, so a
#            consumer's build must resolve it — a reference even though the path is a string.
cat > src/d.cyr <<'EOF'
# Wraps heavy_do() — safe to call heavy_do twice.
fn d_four(): i64 {
    var msg = "heavy_do";
    return 4;
}
EOF
cat > src/e.cyr <<'EOF'
fn e_five(c): i64 {
    if (c == '"') { return heavy_do(5); }
    return 5;
}
EOF
cat > src/f.cyr <<'EOF'
include "lib/heavy.cyr"
fn f_six(): i64 { return 6; }
EOF
# 6.6.10 — one leaf per declaration spelling (axes 11-15), and an unbalanced one (axis 16).
cat > lib/attrleaf.cyr <<'EOF'
#inline fn attrleaf_do(x): i64 { return x + 11; }
EOF
cat > lib/indleaf.cyr <<'EOF'
    fn indleaf_do(x): i64 { return x + 12; }
EOF
cat > lib/publeaf.cyr <<'EOF'
pub fn publeaf_do(x): i64 { return x + 13; }
EOF
printf 'fn\ttableaf_do(x): i64 { return x + 14; }\n' > lib/tableaf.cyr
cat > lib/enumleaf.cyr <<'EOF'
enum EnumLeafK { ENUMLEAF_A = 15; ENUMLEAF_B; }
EOF
cat > lib/skewleaf.cyr <<'EOF'
#ifdef CYRIUS_TARGET_NO_SUCH_TARGET
fn skewleaf_head(x): i64 {
#endif
var skewleaf_mid = 1;
#ifndef CYRIUS_TARGET_NO_SUCH_TARGET
fn skewleaf_head(x): i64 {
#endif
    return x;
}
fn skewleaf_do(x): i64 { return x + 16; }
var skewleaf_v = 17;
const skewleaf_k = 18;
EOF
cat > lib/armleaf.cyr <<'EOF'
#ifdef CYRIUS_TARGET_NO_SUCH_TARGET
fn armleaf_head(x): i64 {
#endif
#ifndef CYRIUS_TARGET_NO_SUCH_TARGET
fn armleaf_head(x): i64 {
#endif
    return x;
}
var armleaf_v = 25;
EOF
printf 'struct Mq { x; }\nimpl Mq { fn m1(self) { return 19; } }\n' > lib/metleaf.cyr
printf '# the fields, why\n#derive(accessors)\n# a comment between\n\npub struct Dq { x: i64; y; cb: *fn(i64, i64): i64; }\n' > lib/derleaf.cyr
printf 'mod dm;\n#derive(accessors)\nstruct Wq { x; }\n' > lib/dmleaf.cyr
printf 'include "lib/string.cyr"\ninclude "lib/alloc.cyr"\ninclude "lib/str.cyr"\ninclude "lib/vec.cyr"\ninclude "lib/fmt.cyr"\n#derive(Serialize)\nenum Cq { CQ_A; CQ_B; }\n' > lib/codleaf.cyr
printf 'trait Tq { fn t1(self): i64 { return 24; } }\n' > lib/trtleaf.cyr
printf 'include "lib/trtleaf.cyr"\nstruct Iq { x; }\nimpl Tq for Iq { }\n' > lib/impleaf.cyr
printf 'trait Rq { fn r1(self): i64; }\nstruct Qq { x; }\nimpl Rq for Qq { fn r1(self): i64 { return 28; } }\n' > lib/qualleaf.cyr
printf 'const CONSTLEAF_K = 29;\n' > lib/constleaf.cyr
printf 'struct Yq { x; y; }\n' > lib/typeleaf.cyr
printf 'enum Zq { ZQ_A = 32; }\n' > lib/enumnameleaf.cyr
printf 'fn g_con(): i64 { return CONSTLEAF_K; }\n' > src/g_con.cyr
printf 'var g_dimv: i64[CONSTLEAF_K];\nfn g_dim(): i64 { return g_dimv[0]; }\n' > src/g_dim.cyr
printf 'fn g_typ(p: *Yq): i64 { return p.y; }\n' > src/g_typ.cyr
printf 'fn g_lit(): i64 { var q = Yq { 1, 2 }; return q.y; }\n' > src/g_lit.cyr
printf 'fn g_enn(): i64 { return Zq.ZQ_A; }\n' > src/g_enn.cyr
printf 'fn g_skewk(): i64 { return skewleaf_k; }\n' > src/g_skewk.cyr
printf 'fn g_qdef(p): i64 { return Iq_Tq_t1(p); }\n' > src/g_qdef.cyr
printf 'fn g_qual(p): i64 { return Qq_Rq_r1(p); }\n' > src/g_qual.cyr
printf 'fn g_met(): i64 { return Mq_m1(0); }\n' > src/g_met.cyr
printf 'fn g_get(p): i64 { return Dq_x(p); }\n' > src/g_get.cyr
printf 'fn g_set(p): i64 { return Dq_set_y(p, 1); }\n' > src/g_set.cyr
printf 'fn g_dmod(p): i64 { return dm_Wq_x(p); }\n' > src/g_dmod.cyr
printf 'fn g_cod(v, sb): i64 { return Cq_to_json(v, sb); }\n' > src/g_cod.cyr
printf 'fn g_def(p): i64 { return Iq_t1(p); }\n' > src/g_def.cyr
printf 'fn g_arm(): i64 { return armleaf_v; }\n' > src/g_arm.cyr
printf 'fn g_hook(p): i64 { return Dq_nope(p) + Mq_nope(p) + Dq_i64(p); }\n' > src/g_hook.cyr
printf 'mod ml;\nfn scoped(x): i64 { return x + 18; }\n' > lib/modleaf.cyr
printf 'fn g_mod(): i64 { return ml_scoped(1); }\n' > src/g_mod.cyr
printf 'mod ul;\nfn aliased(x): i64 { return x + 19; }\nuse ul.aliased;\n' > lib/useleaf.cyr
printf 'fn g_als(): i64 { return aliased(1); }\n' > src/g_als.cyr
printf 'fn g_attr(): i64 { return attrleaf_do(1); }\n' > src/g_attr.cyr
printf 'fn g_ind(): i64 { return indleaf_do(1); }\n' > src/g_ind.cyr
printf 'fn g_pub(): i64 { return publeaf_do(1); }\n' > src/g_pub.cyr
printf 'fn g_tab(): i64 { return tableaf_do(1); }\n' > src/g_tab.cyr
printf 'fn g_enm(): i64 { return ENUMLEAF_A; }\n' > src/g_enm.cyr
printf 'fn g_skew(): i64 { return skewleaf_v; }\n' > src/g_skew.cyr
printf 'fn g_skewfn(): i64 { return skewleaf_do(1); }\n' > src/g_skewfn.cyr
cat > src/lib.cyr <<'EOF'
include "src/a.cyr"
include "src/b.cyr"
include "src/c.cyr"
EOF
cat > cyrius.cyml <<'EOF'
[package]
name = "pf"
version = "0.1.0"

[deps]
stdlib = ["dispatch", "plainleaf", "heavy", "attrleaf", "indleaf", "publeaf", "tableaf", "enumleaf", "skewleaf"]

[lib]
modules = ["src/a.cyr", "src/b.cyr", "src/c.cyr"]

[lib.small]
modules = ["src/a.cyr"]

[lib.bare]
modules = ["src/c.cyr"]

[lib.words]
modules = ["src/d.cyr"]

[lib.chr]
modules = ["src/e.cyr"]

[lib.inc]
modules = ["src/f.cyr"]

[lib.attr]
modules = ["src/g_attr.cyr"]

[lib.ind]
modules = ["src/g_ind.cyr"]

[lib.pubp]
modules = ["src/g_pub.cyr"]

[lib.tab]
modules = ["src/g_tab.cyr"]

[lib.enm]
modules = ["src/g_enm.cyr"]

[lib.skew]
modules = ["src/g_skew.cyr"]

[lib.skewfn]
modules = ["src/g_skewfn.cyr"]

[lib.mod]
modules = ["src/g_mod.cyr"]
EOF
for pr in met get set dmod cod def arm hook qdef qual con dim typ lit enn skewk als; do printf '\n[lib.%s]\nmodules = ["src/g_%s.cyr"]\n' "$pr" "$pr" >> cyrius.cyml; done

# The fake leaves must live where [deps].stdlib resolves them (CYRIUS_HOME/lib) AND where
# the prune's own scan looks first (the package's ./lib).
cp lib/dispatch.cyr lib/dispatch_impl.cyr lib/plainleaf.cyr lib/heavy.cyr "$W/home/lib/"
cp lib/attrleaf.cyr lib/indleaf.cyr lib/publeaf.cyr lib/tableaf.cyr lib/enumleaf.cyr lib/skewleaf.cyr lib/modleaf.cyr "$W/home/lib/"
cp lib/armleaf.cyr lib/metleaf.cyr lib/derleaf.cyr lib/dmleaf.cyr lib/codleaf.cyr lib/trtleaf.cyr lib/impleaf.cyr lib/qualleaf.cyr "$W/home/lib/"
cp lib/constleaf.cyr lib/typeleaf.cyr lib/enumnameleaf.cyr lib/useleaf.cyr "$W/home/lib/"

"$CLI" distlib      > "$W/base.log"  2>&1 || true
"$CLI" distlib small > "$W/prof.log" 2>&1 || true
"$CLI" distlib bare  > "$W/bare.log" 2>&1 || true
"$CLI" distlib words > "$W/words.log" 2>&1 || true
"$CLI" distlib chr   > "$W/chr.log" 2>&1 || true
"$CLI" distlib inc   > "$W/inc.log" 2>&1 || true
for pr in attr ind pubp tab enm skewfn mod met get set dmod cod def arm hook qdef qual con dim typ lit enn als; do "$CLI" distlib "$pr" > "$W/$pr.log" 2>&1 || true; done
SKEW_RC=0; "$CLI" distlib skew > "$W/skew.log" 2>&1 || SKEW_RC=$?
SKEWK_RC=0; "$CLI" distlib skewk > "$W/skewk.log" 2>&1 || SKEWK_RC=$?

# PREMISE ROW — if the bundles did not build, every axis below is vacuous.
if [ ! -f dist/pf.cyr ] || [ ! -f dist/pf-small.cyr ]; then
    echo "  FAIL premise: distlib produced no bundle — the axes below would pass vacuously"
    sed -n '1,6p' "$W/base.log" | sed 's/^/    /'
    echo "FAIL: distlib-profile-sidecar"; exit 1
fi
echo "  ok premise: both bundles built (base + profile)"

fail=0
leaves() { grep -v '^#' "$1" 2>/dev/null | grep -v '^$' | sort | tr '\n' ' ' || true; }   # || true: an all-comment sidecar under pipefail

# --- axis 1: THE HEADLINE — the profile sidecar must EXIST ---
if [ ! -f dist/pf-small.deps ]; then
    echo "  FAIL axis 1: dist/pf-small.deps was never created (the filed symptom)"; fail=1
else
    echo "  ok axis 1: dist/pf-small.deps exists"
fi

# --- axis 2: it must not simply copy the base (no over-report) ---
B=$(leaves dist/pf.deps); S=$(leaves dist/pf-small.deps)
if [ "$B" = "$S" ]; then
    echo "  FAIL axis 2: profile sidecar equals the base's [$B] — it is not scoped to the profile"; fail=1
else
    echo "  ok axis 2: profile [$S] is narrower than base [$B]"
fi

# --- axis 3 (ANTI-VACUOUS for axis 1): it must CONTAIN the leaf the profile really needs ---
# Without this, "always write the file" passes axis 1 with an empty file — which is the ranga
# symptom exactly, and would be a regression dressed as a fix.
case " $S " in
    *" dispatch "*) echo "  ok axis 3: the referenced leaf 'dispatch' is present" ;;
    *) echo "  FAIL axis 3 (anti-vacuous): 'dispatch' missing from [$S] — the small profile calls dispatch_do(), so the sidecar UNDER-reports and a consumer following it cannot build"; fail=1 ;;
esac

# --- axis 4 (the DISPATCHER axis): a leaf that defines nothing itself must survive ---
# `lib/dispatch.cyr` has ONE top-level definition (`_dispatch_marker`) which the bundle never
# names; `dispatch_do` lives in its private peer. Judging the leaf only by what it literally
# spells drops it — and drops exactly the leaf the consumer cannot compile without.
if [ "$fail" -eq 0 ]; then echo "  ok axis 4: the dispatcher leaf survived on its private peer's symbol"; fi

# --- axis 5 (ANTI-VACUOUS for axis 4): recursion must NOT follow non-private includes ---
# `lib/dispatch.cyr` also includes `lib/plainleaf.cyr`, which is NOT name-prefixed and is a
# leaf in its own right. The small profile never calls `plainleaf_do`. If the peer recursion
# is unguarded, `plainleaf` is kept merely because `dispatch` includes it — which is how a
# real `tls_native` (it includes alloc/string/io/sigil) stayed in sit's read profile while
# none of its 27 symbols appeared in the bundle.
case " $S " in
    *" heavy "*) echo "  FAIL axis 5 (anti-vacuous): 'heavy' kept in [$S] though the small profile never calls heavy_do — the peer recursion is following NON-private includes, so heavy rode in on plainleaf. This is exactly how tls_native survived sit's read profile."; fail=1 ;;
    *) echo "  ok axis 5: a non-prefixed include is not pulled in transitively" ;;
esac

# --- axis 7 (ANTI-VACUOUS for the always-write rule): an EMPTY profile still gets a file ---
# `src/c.cyr` references no leaf, so `bare`'s pruned set is legitimately empty. Under the old
# `vec_len(req_leaves) > 0` guard that wrote NO file — and a consumer following the sidecar
# then silently fell back to the BASE sidecar, the superset the profile exists to avoid.
# Axes 1-3 cannot see this: their profile has a non-empty set, so the guard never fires.
if [ ! -f dist/pf-bare.deps ]; then
    echo "  FAIL axis 7 (anti-vacuous): dist/pf-bare.deps absent — an empty profile writes no sidecar, so a consumer inherits the base's [$B]"; fail=1
else
    BARE=$(leaves dist/pf-bare.deps)
    if [ -n "$BARE" ]; then
        echo "  FAIL axis 7: pf-bare.deps should be empty but carries [$BARE]"; fail=1
    else
        echo "  ok axis 7: an empty profile still emits its sidecar (0 leaves, file present)"
    fi
fi

# --- axis 6: the BASE sidecar is unchanged by all of this ---
case " $B " in
    *" dispatch "*) case " $B " in
        *" plainleaf "*) echo "  ok axis 6: base sidecar still carries both leaves" ;;
        *) echo "  FAIL axis 6: base sidecar lost 'plainleaf' [$B]"; fail=1 ;;
    esac ;;
    *) echo "  FAIL axis 6: base sidecar lost 'dispatch' [$B]"; fail=1 ;;
esac

# --- axes 8-10 (6.6.9): comments and strings are not references; code and includes are ---
# Premise for all three: each profile bundle was built (with no bundle there is no sidecar,
# and "heavy absent" would then pass axis 8 vacuously).
for pr in words chr inc; do
    if [ ! -f "dist/pf-$pr.cyr" ] || [ ! -f "dist/pf-$pr.deps" ]; then
        echo "  FAIL premise: dist/pf-$pr.cyr/.deps not written"; sed -n '1,4p' "$W/$pr.log" | sed 's/^/    /'; fail=1
    fi
done
WD=$(leaves dist/pf-words.deps); CH=$(leaves dist/pf-chr.deps); IN=$(leaves dist/pf-inc.deps)
case " $WD " in
    *" heavy "*) echo "  FAIL axis 8: 'heavy' kept in [$WD] though pf-words names heavy_do only in a comment and a string — a comment or string is being read as a reference (vani, pre-6.6.18: a comment edit took dist/vani-core.deps from 3 leaves to 8)"; fail=1 ;;
    *) echo "  ok axis 8: a comment- or string-only mention keeps no leaf [$WD]" ;;
esac
# (Through 6.6.17 this asserted the PRUNE kept it, not the loop; 6.6.18 removed the prune, so
# the compiler — which never misreads a char literal — is the only reader left.)
case " $CH " in
    *" heavy "*) echo "  ok axis 9: a real call after a char literal keeps 'heavy' (via the verify)" ;;
    *) echo "  FAIL axis 9 (anti-vacuous for 8): 'heavy' missing from [$CH] — e_five() calls heavy_do"; fail=1 ;;
esac
case " $IN " in
    *" heavy "*) echo "  ok axis 10: an explicit include of lib/heavy.cyr keeps 'heavy'" ;;
    *) echo "  FAIL axis 10: 'heavy' missing from [$IN] — the bundle keeps its include of lib/heavy.cyr, so a consumer following this sidecar cannot resolve it"; fail=1 ;;
esac

# --- axes 11-15 (6.6.10): every declaration spelling keeps its leaf AT THE PRUNE ---
spelled() {   # $1 profile, $2 leaf, $3 axis, $4 spelling
    if [ ! -f "dist/pf-$1.deps" ]; then
        echo "  FAIL axis $3: dist/pf-$1.deps not written"; sed -n '1,4p' "$W/$1.log" | sed 's/^/    /'; fail=1; return
    fi
    L=$(leaves "dist/pf-$1.deps")
    case " $L " in
        *" $2 "*) echo "  ok axis $3: a $4 leaf is present via the verify [$L]" ;;
        *) echo "  FAIL axis $3: '$2' missing from [$L] — its only symbol is spelled '$4', and the sidecar was written without it"; fail=1 ;;
    esac
}
spelled attr attrleaf 11 "#inline fn"
spelled ind  indleaf  12 "indented top-level fn"
spelled pubp publeaf  13 "pub fn"
spelled tab  tableaf  14 "fn<TAB>"
spelled enm  enumleaf 15 "enum member"
spelled skewfn skewleaf 17 "fn below two arms that share a brace"
spelled mod  modleaf  18 "fn below a mod"
spelled met  metleaf  19 "method of an impl"
spelled get  derleaf  20 "#derive(accessors) getter"
spelled set  derleaf  21 "#derive(accessors) setter"
spelled dmod dmleaf   22 "#derive(accessors) getter below a mod"
spelled cod  codleaf  23 "#derive(Serialize) codec"
spelled def  impleaf  24 "trait's default body"
spelled arm  armleaf  25 "var below two arms that share a brace"
spelled qdef impleaf  27 "trait's default body, by its qualified name"
spelled qual qualleaf 28 "trait's method, by its qualified name"
spelled con  constleaf 29 "const"
spelled dim  constleaf 30 "const, used as a size"
spelled typ  typeleaf 31 "struct, as a parameter's type"
spelled lit  typeleaf 32 "struct, in a literal"
spelled enn  enumnameleaf 33 "enum, by its own name"
spelled als  useleaf  35 "fn below a mod, by the name a use binds"

# --- axis 26: the form of a made name is not enough: no leaf defines Dq_nope or Mq_nope ---
HK=$(leaves dist/pf-hook.deps)
if [ ! -f dist/pf-hook.deps ]; then echo "  FAIL axis 26: dist/pf-hook.deps not written"; sed -n '1,4p' "$W/hook.log" | sed 's/^/    /'; fail=1
elif [ -n "$HK" ]; then echo "  FAIL axis 26: a consumer's hooks Dq_nope and Mq_nope put [$HK] in the sidecar"; fail=1
elif ! grep -q 'Dq_nope' "$W/hook.log"; then echo "  FAIL axis 26: the warning does not name Dq_nope"; fail=1
else echo "  ok axis 26: Dq_nope and Mq_nope are nobody's: no leaf, and the warning names them"; fi

# --- axis 34: as axis 16, for a const ---
if [ "$SKEWK_RC" -ne 0 ] && grep -q "skewleaf_k" "$W/skewk.log" && grep -q "skewleaf.cyr" "$W/skewk.log" && [ ! -f dist/pf-skewk.deps ]; then
    echo "  ok axis 34: an unreadable const is a hard error naming skewleaf_k and skewleaf.cyr (rc $SKEWK_RC)"
else echo "  FAIL axis 34: distlib skewk: rc $SKEWK_RC, sidecar [$(leaves dist/pf-skewk.deps)]"; sed -n '1,4p' "$W/skewk.log" | sed 's/^/    /'; fail=1; fi

# --- axis 16 (6.6.10): a declaration the reader cannot see is a HARD ERROR, not a short file ---
# skewleaf.cyr opens a brace in each of two conditionals and closes one, so the reader is still at
# depth 1 when `skewleaf_v` is declared, where a `var` is a local. (Until 6.7.22 the fn there was as
# unseen: axis 17. A fn body holds no fn, so any fn is a declaration to it now. Two arms, or two
# conditionals with no code between, are read as the compiler reads them: axis 25.) The verify loop used to read the
# still-undefined symbol as "not stdlib" (`raw == 0 → continue`) and write the sidecar
# without the leaf, at rc 0.
if [ "$SKEW_RC" -eq 0 ]; then
    echo "  FAIL axis 16: distlib skew exited 0 — the leaf it needs is declared where the reader cannot see it, and it wrote the sidecar anyway [$(leaves dist/pf-skew.deps 2>/dev/null)]"; fail=1
elif ! grep -q "skewleaf_v" "$W/skew.log" || ! grep -q "skewleaf.cyr" "$W/skew.log"; then
    echo "  FAIL axis 16: distlib skew failed (rc $SKEW_RC) without naming the symbol and the file"; sed -n '1,6p' "$W/skew.log" | sed 's/^/    /'; fail=1
elif [ -f dist/pf-skew.deps ]; then
    echo "  FAIL axis 16: distlib skew failed but still left dist/pf-skew.deps behind"; fail=1
else
    echo "  ok axis 16: an unreadable declaration is a hard error naming skewleaf_v and skewleaf.cyr (rc $SKEW_RC)"
fi

[ "$fail" -eq 0 ] || { echo "FAIL: distlib-profile-sidecar"; exit 1; }
echo "PASS: distlib-profile-sidecar — profiles emit a sidecar scoped to their own references"
