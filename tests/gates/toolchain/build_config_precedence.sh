#!/bin/sh
# build_config_precedence.sh — 6.6.17 (P1 item 1). `[build] dce` and `defines` are read, each
# resolves argument > environment > manifest > default, and what the compiler RECEIVES is the
# resolved value. `[build] strict` is READ since 6.7.19 (D6: cycc --strict refuses one public fn
# defined in two files): the manifest rung and the argument, no environment channel; through
# 6.7.18 it was HELD (warned, unread) because the flag did nothing. `[build] target` (held),
# `[build] features` (dropped) and an unknown `[build]` key are warned by name; the declared
# synonym `src` is not.
#
# WHY: `[build] defines` was declared by 3 manifests (ark, sakshi, sigil) and read by nothing —
# their CI lines repeat it as `-D`; DCE was set by env on ~200 CI lines across 57 repos with no
# manifest key. Each key is checked at every rung, and the effect is observed where it lands: a
# STUB compiler (a shell script standing in for cycc) records the argv and the CYRIUS_DCE it was
# handed and then runs the real cycc, and the built program's exit code encodes which defines
# reached it.
#
# 6.8.6: `dce` is one key for every verb that compiles a program, and the compiler gets the resolved value whatever rung
# gave it (CYRIUS_DCE=1 or =0; it got nothing for `dce = false`); `--no-dce` is `build`'s other argument. One row for each
# verb: what is run, tested or judged is what `build` builds. distlib, publish and package hand over what the shell has;
# capacity is always compiled without it. A verb that joins main()'s list of those that compile and has no row here is a
# FAIL. `lint` (its syntax pass) and `lsp` compile too and hand over what the shell has; `cyrius help manifest` names
# each verb that does not read the key.
#
# ROWS, per read key: default; manifest beats default; environment beats manifest; argument beats
# environment. CYRIUS_DCE: empty = unset, 0 / 1 accepted, anything else refused by name. Plus: a
# mistyped value is refused by name and builds nothing; a define holding a newline is refused (it
# would start a new source line in the compiled unit); held / dropped / unknown keys warn by name
# and the build still succeeds; the consumer manifests that DECLARE defines (ark, sigil —
# verbatim fixtures) now resolve them.
#
# 6.7.8 (C2-7) — `[build] bounds` / CYRIUS_BOUNDS / --bounds, the bounds-checked mode, whose lowest
# rung is the entry file's `#bounds` line (cycc's own): 9 rung combinations on `cyrius build`, each
# observed twice — the CYRIUS_BOUNDS the stub was handed and the program's exit code under the real
# cycc (5 when the CYRIUS_BOUNDS predefine is visible); a manifest `false` beats `#bounds` (it is
# handed down as CYRIUS_BOUNDS=0); bad values refused by name; the injected entry is FIRST. Then the
# other verbs that take --bounds — test (a file and a directory), tests, fuzz, run — and
# `[build] bounds` reaching test / fuzz; `bench --bounds` is an unknown option. Mutation ledger:
# tests/gates/frontend/bounds_mode_checked.sh (M14, M15, M29).
#
# 6.8.8 — `[build] release` / CYRIUS_RELEASE / --release, --no-release, an optimized build (the user's E5), whose lowest rung
# is the entry file's `#release` line: 9 rung combinations on `cyrius build`, each observed twice: the CYRIUS_RELEASE that
# the stub was handed, and the image, which is the optimized one or the plain one. Every verb that reads `dce` reads it, and
# capacity; the argument is `build`'s alone. What the switch does in the compiler: tests/gates/frontend/release_switch.sh.
#
# 6.7.22 — a define is checked by one rule whatever gave it (`_cfg_define_ok`): NAME=VALUE warned, a non-name refused.
# mutant: eq_silent cbt/manifest.cyr _cfg_define_ok "if (c == 61) { return _cfg_define_eq(d, s, e, where); }" => "if (c == 61) { return 0; }" -> "build -D LEVEL=3: 0 warnings"
# mutant: eq_every_unit cbt/manifest.cyr _cfg_define_eq "vec_push(_cfg_eq_said, d);" => "" -> "CYRIUS_DEFINES=LEVEL=3 test"
# mutant: name_unchecked cbt/manifest.cyr _cfg_define_ok "return _cfg_define_bad(\"a define is not a name\", d, where);" => "return 0;" -> "CYRIUS_DEFINES=ALPHA,9X"
# mutant: dce_default_turned cbt/manifest.cyr _cfg_dce_rungs "_cfg_put(_CK_DCE, 1, _CFG_DEFAULT, 0);" => "_cfg_put(_CK_DCE, 0, _CFG_DEFAULT, 0);" -> "dce default"
# mutant: dce_false_inherits cbt/build.cyr _cc_flag_inject "if (_cfg_dce_inject == 2) { vec_push(inj, \"CYRIUS_DCE=0\"); }" => "" -> "dce manifest false"
# mutant: dce_build_alone cbt/cyrius.cyr main "if (_cfg_apply_dce(cmd) != 0) { return 1; }" => "" -> "dce: cyrius run"
# mutant: dce_coverage_left_out cbt/manifest.cyr _cfg_dce_verb "    if (streq(v, \"coverage\") == 1) { return 1; }\n" => "" -> "dce: cyrius coverage"
# mutant: dce_distlib_hands cbt/manifest.cyr _cfg_dce_verb "    if (streq(v, \"distlib\") == 1 || streq(v, \"publish\") == 1) { return 0; }\n" => "" -> "dce: cyrius distlib"
# mutant: dce_publish_hands cbt/manifest.cyr _cfg_dce_verb " || streq(v, \"publish\") == 1" => "" -> "dce: cyrius publish"
# mutant: dce_package_reads cbt/manifest.cyr _cfg_dce_verb "    if (streq(v, \"package\") == 1) { return 0; }\n" => "" -> "dce: cyrius package"
# mutant: dce_capacity cbt/manifest.cyr _cfg_dce_verb "    if (streq(v, \"capacity\") == 1) { return 2; }\n" => "" -> "dce: cyrius capacity"
# mutant: dce_help_leaves_out cbt/manifest.cyr _mf_vocab_a "distlib, lint, lsp, package, publish, pulsar and self:" => "distlib, package and publish:" -> "dce: cyrius help manifest names"
# mutant: dce_verb_without_row cbt/cyrius.cyr main "if (streq(cmd, \"build\") == 1 || streq(cmd, \"run\") == 1 ||" => "if (streq(cmd, \"build\") == 1 || streq(cmd, \"retry\") == 1 || streq(cmd, \"run\") == 1 ||" -> "no row here says"
# mutant: release_false_inherits cbt/build.cyr _cc_flag_inject "if (_cfg_release_inject == 2) { vec_push(inj, \"CYRIUS_RELEASE=0\"); }" => "" -> "release 3"
# mutant: release_manifest_unread cbt/manifest.cyr _cfg_release_rungs "    if (_cfg_mf_bool(_CK_RELEASE, \"build\", \"release\") != 0) { return 1; }\n" => "" -> "release 4"
# mutant: release_build_alone cbt/cyrius.cyr main "if (_cfg_apply_release(cmd) != 0) { return 1; }" => "" -> "release: cyrius run"
# mutant: release_everywhere cbt/manifest.cyr _cfg_apply_release "if (_cfg_dce_verb(v) == 0) { return 0; }" => "" -> "release: cyrius distlib"
# mutant: release_not_in_capacity cbt/manifest.cyr _cfg_apply_release "if (_cfg_dce_verb(v) == 0) { return 0; }" => "if (_cfg_dce_verb(v) != 1) { return 0; }" -> "release: cyrius capacity"
# mutant: release_inherited_by_soak cbt/core.cyr _env_mode_switch "if (i == 6) { return \"CYRIUS_RELEASE\"; }" => "" -> "release: cyrius soak"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: build_config_precedence: no compiler at $CC"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: build_config_precedence: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
fail() { echo "  FAIL: $*"; FAIL=$((FAIL + 1)); }
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" || { echo "FAIL: build_config_precedence: cbt/cyrius.cyr does not build"; tail -3 "$W/build.err"; exit 1; }
chmod +x "$W/cyrius"
mkdir -p "$W/stub/bin"
cat > "$W/stub/bin/cycc" <<STUB
#!/bin/sh
{ printf 'argv:'; for a in "\$@"; do printf ' %s' "\$a"; done; printf '\ndce:%s\nbounds:%s\nrelease:%s\n' "\${CYRIUS_DCE-unset}" "\${CYRIUS_BOUNDS-unset}" "\${CYRIUS_RELEASE-unset}"; } > "$W/stub.log"
echo "\${CYRIUS_DCE-unset}" >> "$W/stub.all"; echo "\${CYRIUS_RELEASE-unset}" >> "$W/stub.rel"
tr '\\0' '\\n' < /proc/\$\$/environ > "$W/stub.env" 2>/dev/null || true
exec "$CC" "\$@"
STUB
chmod +x "$W/stub/bin/cycc"

mkdir -p "$W/p/src"
cat > "$W/p/src/main.cyr" <<'CYR'
var code = 0;
#ifdef ALPHA
code = code + 1;
#endif
#ifdef BETA
code = code + 2;
#endif
#ifdef GAMMA
code = code + 4;
#endif
fn dead_one(): i64 { return 7; }
syscall(60, code);
CYR
# mk <extra [build] lines> — the fixture manifest
mk() { printf '[package]\nname = "p"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p"\n%b' "$1" > "$W/p/cyrius.cyml"; }
# bld <env assignments...> -- <cli args...> : build through the stub; sets RC, EXIT (program), ARGV, DCE
bld() {
    envs=""; while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs="$envs $1"; shift; done; [ "$#" -gt 0 ] && shift
    rm -f "$W/p/build/p" "$W/stub.log"
    RC=0
    ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_STRICT -u CYRIUS_DEFINES -u CYRIUS_BOUNDS -u CYRIUS_RELEASE $envs CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" build "$@" ) > "$W/out" 2>&1 || RC=$?
    EXIT=none; [ -x "$W/p/build/p" ] && { EXIT=0; "$W/p/build/p" || EXIT=$?; }
    ARGV=""; DCE=""; BND=""; REL=""
    if [ -f "$W/stub.log" ]; then ARGV=$(sed -n 's/^argv://p' "$W/stub.log"); DCE=$(sed -n 's/^dce://p' "$W/stub.log"); BND=$(sed -n 's/^bounds://p' "$W/stub.log"); REL=$(sed -n 's/^release://p' "$W/stub.log"); fi
}
pcfg() { ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_STRICT -u CYRIUS_DEFINES -u CYRIUS_BOUNDS -u CYRIUS_RELEASE "$@" CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" build --print-config ) 2>&1; }
want() {  # want <row> <got> <expected>
    [ "$2" = "$3" ] || { fail "$1: got '$2', expected '$3'"; sed 's/^/      /' "$W/out" | head -4; }
}
has_strict() { case " $ARGV " in *" --strict "*) echo yes ;; *) echo no ;; esac; }

# ── dce ─────────────────────────────────────────────────────────────────────────────────
x=$FAIL
DEF=1   # the default of `dce`: what the compiler gets when no rung is set. Every row below reads it here
# The compiler gets the resolved value on every rung (6.8.6): 1 or 0, never nothing.
mk ''; bld --; want "dce default" "$DCE" "$DEF"
if [ "$DEF" = 1 ]; then said=yes; word=true; else said=no; word=false; fi
got=no; grep -q 'dead code eliminated' "$W/out" && got=yes
want "dce default: the compiler eliminated" "$got" "$said"
want "dce default: lines on dead code from a plain build" "$(grep -c 'unreachable fns\|dead code' "$W/out")" 1
pcfg > "$W/pc"; grep -qF "  build.dce = $word  (default)" "$W/pc" || fail "dce default: --print-config does not report it: $(grep 'build.dce' "$W/pc")"
mk 'dce = true\n'; bld --; want "dce manifest true" "$DCE" 1
grep -q 'dead code eliminated' "$W/out" || fail "dce manifest true: the compiler did not eliminate (no 'dead code eliminated' note)"
mk 'dce = false\n'; bld --; want "dce manifest false" "$DCE" 0
grep -q 'dead code eliminated' "$W/out" && fail "dce manifest false: the compiler eliminated"
mk 'dce = true\n'; bld CYRIUS_DCE=0 --; want "dce environment 0 beats manifest true" "$DCE" 0
mk 'dce = false\n'; bld CYRIUS_DCE=1 --; want "dce environment 1 beats manifest false" "$DCE" 1
mk 'dce = false\n'; bld CYRIUS_DCE=0 -- --dce; want "--dce beats environment and manifest (the inherited 0 is REPLACED)" "$DCE" 1
mk 'dce = true\n'; bld CYRIUS_DCE=1 -- --no-dce; want "--no-dce beats environment and manifest (the inherited 1 is REPLACED)" "$DCE" 0
mk ''; bld -- --dce --no-dce
{ [ "$RC" -ne 0 ] && grep -q -- '--dce and --no-dce contradict each other' "$W/out" && [ "$EXIT" = none ]; } || fail "--dce --no-dce was not refused by name (rc $RC, built: $EXIT)"
( cd "$W/p" && CYRIUS_DCE=1 CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" build --print-config --no-dce ) > "$W/pc" 2>&1; grep -qF '  build.dce = false  (argument: --no-dce)' "$W/pc" || fail "dce: --print-config does not report the argument rung"
pcfg CYRIUS_DCE=0 > "$W/pc"; grep -qF '  build.dce = false  (environment: CYRIUS_DCE)' "$W/pc" || fail "dce: --print-config does not report the environment rung"
[ "$FAIL" = "$x" ] && echo "  ok dce: default $DEF -> manifest true 1 (eliminated), false 0 -> CYRIUS_DCE wins -> --dce / --no-dce win over it; both together are refused"

# The other verbs that compile hand on the same value: what is run, tested or judged is what `build` builds.
x=$FAIL
mkdir -p "$W/p/vt" "$W/p/fuzz" "$W/p/benches" "$W/p/tests/scyr" "$W/p/tests/smcyr"
printf 'fn dead_two(): i64 { return 7; }\nsyscall(60, 0);\n' > "$W/p/vt/a.tcyr"
cp "$W/p/vt/a.tcyr" "$W/p/fuzz/a.fcyr"; cp "$W/p/vt/a.tcyr" "$W/p/benches/a.bcyr"
cp "$W/p/vt/a.tcyr" "$W/p/tests/scyr/a.scyr"; cp "$W/p/vt/a.tcyr" "$W/p/tests/smcyr/a.smcyr"
ASKED=" build"; RASKED=" build"
# vd <want> <manifest line> <env or -> <verb> [args...]: every compile of the verb got CYRIUS_DCE=<want>
vd() { ASKED="$ASKED $4"; _got stub.all dce CYRIUS_DCE "$@"; }
# vr: the same for CYRIUS_RELEASE
vr() { RASKED="$RASKED $4"; _got stub.rel release CYRIUS_RELEASE "$@"; }
_got() {
    _l=$1; _k=$2; _n=$3; _w=$4; _m=$5; mk "$5"; _e=""; [ "$6" = - ] || _e=$6; shift 6
    rm -f "$W/stub.log" "$W/stub.all" "$W/stub.rel"
    ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_RELEASE -u CYRIUS_DEFINES -u CYRIUS_BOUNDS $_e CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" "$@" ) > "$W/vb.out" 2>&1 || true
    _g=$(sort -u "$W/$_l" 2> /dev/null | tr '\n' ' ')
    [ "$_g" = "$_w " ] || fail "$_k: cyrius $* (manifest '$_m', env '$_e') handed the compiler $_n='$_g', want $_w: $(head -2 "$W/vb.out" | tr '\n' ' ')"
}
# both values and none of the key `release`, for a verb that reads it
vr3() { vr unset '' - "$@"; vr 1 'release = true\n' - "$@"; vr 0 'release = false\n' - "$@"; }
for v in "run src/main.cyr" "test vt/a.tcyr" "test vt" "check src/main.cyr" "bench benches/a.bcyr" "fuzz fuzz/a.fcyr" smoke; do
    # shellcheck disable=SC2086
    vd "$DEF" '' - $v
    # shellcheck disable=SC2086
    vd 1 'dce = true\n' - $v
    # shellcheck disable=SC2086
    vd 0 'dce = false\n' - $v
    # shellcheck disable=SC2086
    vr3 $v
done
# doctest compiles the examples of a file's comments, coverage --exec and audit the tests they find
printf '# >>> syscall(60, 0);\n# === 0\nfn doc_one(): i64 { return 7; }\n' > "$W/p/src/doc.cyr"
cp "$W/p/vt/a.tcyr" "$W/p/tests/a.tcyr"
for v in "doctest src/doc.cyr" "coverage --exec=src/main.cyr" audit; do
    # shellcheck disable=SC2086
    vd "$DEF" '' - $v
    # shellcheck disable=SC2086
    vd 1 'dce = true\n' - $v
    # shellcheck disable=SC2086
    vd 0 'dce = false\n' - $v
    # shellcheck disable=SC2086
    vr3 $v
done
rm -f "$W/p/tests/a.tcyr"
# distlib, and publish through it, checks a bundle whose fns nothing calls: they hand over nothing of their own
printf '1.0.0\n' > "$W/p/VERSION"; ln -s "$ROOT/lib" "$W/stub/lib"
for c in cycc_aarch64 cycc_riscv64; do   # the sidecar's verify wants one for each target; only the host's compile is judged here
    printf '#!/bin/sh\ncat > /dev/null\necho x\n' > "$W/stub/bin/$c"; chmod +x "$W/stub/bin/$c"
done
vd unset 'dce = true\n[lib]\nmodules = ["src/doc.cyr"]\n' - distlib
[ -s "$W/p/dist/p.cyr" ] || fail "dce: cyrius distlib wrote no bundle, so its self-check did not run: $(head -2 "$W/vb.out" | tr '\n' ' ')"
vd 0 '[lib]\nmodules = ["src/doc.cyr"]\n' CYRIUS_DCE=0 distlib
vr unset 'release = true\n[lib]\nmodules = ["src/doc.cyr"]\n' - distlib
rm -rf "$W/p/dist"
vd unset 'dce = true\n[lib]\nmodules = ["src/doc.cyr"]\n' "GIT_DIR=$W/nogit" publish   # its `git tag` finds no repository
vr unset 'release = true\n[lib]\nmodules = ["src/doc.cyr"]\n' "GIT_DIR=$W/nogit" publish
[ -s "$W/p/dist/p.cyr" ] || fail "dce: cyrius publish wrote no bundle, so its self-check did not run: $(head -2 "$W/vb.out" | tr '\n' ' ')"
rm -rf "$W/stub/lib" "$W/stub/bin/cycc_aarch64" "$W/stub/bin/cycc_riscv64" "$W/p/VERSION" "$W/p/dist" "$W/p/cyrius.lock"
# package is left as it was (the user, 2026-10-15: 6.7.13's D44): what the shell has, whatever the manifest says
vd unset 'dce = true\n' - package
vd 1 'dce = false\n' CYRIUS_DCE=1 package
vr unset 'release = true\n' - package
# so are lint's syntax pass, whose program is thrown away, and lsp, which builds a tool of the toolchain
mkdir -p "$W/p/programs"; cp "$W/p/src/main.cyr" "$W/p/programs/cyrius-lsp.cyr"
for v in "lint src/main.cyr" lsp; do
    # shellcheck disable=SC2086
    vd unset 'dce = true\n' - $v
    # shellcheck disable=SC2086
    vd 1 'dce = false\n' CYRIUS_DCE=1 $v
    # shellcheck disable=SC2086
    vr unset 'release = true\n' - $v
done
rm -rf "$W/p/programs" "$W/stub/bin/cyrius-lsp"
# soak compiles the compiler too, with no mode switch at all (`_env_mode_switch`), and then the tests/scyr harnesses
: > "$W/p/src/main_cx.cyr"   # a compiler's tree (`_is_compiler_tree`, 6.8.8)
vd "1 unset" '' CYRIUS_DCE=1 soak 1
vd "0 unset" 'dce = false\n' - soak 1
vr "1 unset" '' CYRIUS_RELEASE=1 soak 1
vr "1 unset" 'release = true\n' - soak 1
rm "$W/p/src/main_cx.cyr"
# ... and in any other project the project's tests, as test does
vd 1 'dce = false\n' CYRIUS_DCE=1 soak 1
vd 0 'dce = false\n' - soak 1
vd 0 '' CYRIUS_DCE=0 test vt
vd 1 'dce = false\n' CYRIUS_DCE=1 test vt
# capacity measures the whole program: always compiled without it, whatever is set
vd 0 '' - capacity src/main.cyr
vd 0 'dce = true\n' CYRIUS_DCE=1 capacity src/main.cyr
vr3 capacity src/main.cyr   # the code that `build` writes is the code that it measures
# a value that is neither is refused by each of them, as by `build`, before anything compiles
bad() {   # bad <manifest line> <env or -> <text>
    mk "$1"; _e=""; [ "$2" = - ] || _e=$2; _r=0
    rm -f "$W/stub.log"
    ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_RELEASE $_e CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" test vt ) > "$W/vb.out" 2>&1 || _r=$?
    { [ "$_r" = 1 ] && grep -qxF "$3" "$W/vb.out" && [ ! -f "$W/stub.log" ]; } || fail "a bad value: cyrius test (manifest '$1', env '$2') was not refused by name (rc $_r): $(head -2 "$W/vb.out" | tr '\n' ' ')"
}
bad '' CYRIUS_DCE=true 'error: CYRIUS_DCE must be 0 or 1 (or unset): true'
bad 'dce = "yes"\n' - 'error: cyrius.cyml [build] dce must be true or false'
bad '' CYRIUS_RELEASE=fast 'error: CYRIUS_RELEASE must be 0 or 1 (or unset): fast'
bad 'release = 1\n' - 'error: cyrius.cyml [build] release must be true or false'
rm -rf "$W/p/vt" "$W/p/fuzz" "$W/p/benches" "$W/p/tests"
# a verb that joins main()'s list of those that compile gets a row here
n=0
for v in $(sed -n '/# AUTO_DEPS_VERBS BEGIN/,/# AUTO_DEPS_VERBS END/p' cbt/cyrius.cyr | grep -o 'streq(cmd, "[a-z]*")' | sed 's/.*"\([a-z]*\)".*/\1/' | sort -u); do
    n=$((n + 1))
    case "$ASKED " in *" $v "*) ;; *) fail "dce: cyrius $v compiles, and no row here says what it hands the compiler" ;; esac
    case "$RASKED " in *" $v "*) ;; *) fail "release: cyrius $v compiles, and no row here says what it hands the compiler" ;; esac
done
# what `cyrius help manifest` says of the key: these, and the two that build the toolchain itself (`_envp_self_build`)
said=$("$W/cyrius" help manifest | sed -n 's/^  \[build\]  *dce  *.*every compile but those of \([^:]*\):.*/\1/p' | tr -d ',')
[ "$said" = "capacity distlib lint lsp package publish pulsar and self" ] || fail "dce: cyrius help manifest names '$said' as the verbs that do not read the key"
said=$("$W/cyrius" help manifest | sed -n 's/^  \[build\]  *release  *.*every compile but those of \([^:]*\):.*/\1/p' | tr -d ',')
[ "$said" = "distlib lint lsp package publish pulsar and self" ] || fail "release: cyrius help manifest names '$said' as the verbs that do not read the key"
[ "$n" -ge 15 ] || fail "dce: only $n verbs read from the AUTO_DEPS_VERBS list of cbt/cyrius.cyr"
[ "$FAIL" = "$x" ] && echo "  ok dce (verbs): run, test, check, bench, fuzz, smoke, soak, doctest, coverage --exec and audit hand the compiler the resolved value; distlib, publish, package, lint and lsp what the shell has, capacity always 0; no verb that compiles is left out. \`release\`: the same verbs and capacity"

# ── strict: READ (6.7.19's D6) ──────────────────────────────────────────────────────────
# `[build] strict = true` hands cycc `--strict` (one public fn defined in two files is refused —
# tests/gates/frontend/duplicate_fn_across_files_strict.sh holds what it does), `false` does not,
# the argument beats the manifest, there is no environment channel, and the key is no longer
# warned as HELD (through 6.7.18 it was warned and unread).
x=$FAIL
mk ''; bld --; want "strict default" "$(has_strict)" no
mk 'strict = true\n'; bld --; want "strict manifest true reaches cycc" "$(has_strict)" yes
if grep -q 'strict is HELD' "$W/out"; then fail "a manifest strict is still warned as HELD"; fi
want "strict manifest true: the clean program still builds and runs" "$RC/$EXIT" 0/0
mk 'strict = false\n'; bld --; want "strict manifest false" "$(has_strict)" no
mk 'strict = false\n'; bld -- --strict; want "strict argument beats the manifest" "$(has_strict)" yes
mk ''; bld CYRIUS_STRICT=1 --; want "CYRIUS_STRICT is not a channel" "$(has_strict)" no
mk ''; bld -- --strict; want "strict argument passed through" "$(has_strict)" yes
[ "$FAIL" = "$x" ] && echo "  ok strict: read — [build] strict true / false reaches cycc, --strict beats it, CYRIUS_STRICT ignored"

# ── environment values ──────────────────────────────────────────────────────────────────
x=$FAIL
mk 'dce = true\n'; bld CYRIUS_DCE= --; want "an EMPTY CYRIUS_DCE is unset (the manifest's true stands)" "$DCE" 1
mk ''; bld CYRIUS_DCE=true --
[ "$RC" -ne 0 ] && grep -q 'CYRIUS_DCE must be 0 or 1 (or unset): true' "$W/out" && [ "$EXIT" = none ] || fail "CYRIUS_DCE=true was not refused by name (rc $RC, built: $EXIT)"
[ "$FAIL" = "$x" ] && echo "  ok environment: CYRIUS_DCE empty = unset, 0/1 accepted, 'true' refused by name"

# ── defines ─────────────────────────────────────────────────────────────────────────────
x=$FAIL
mk ''; bld --; want "defines default (exit code = the defines that arrived)" "$EXIT" 0
mk 'defines = ["ALPHA"]\n'; bld --; want "defines manifest" "$EXIT" 1
mk 'defines = ["ALPHA"]\n'; bld CYRIUS_DEFINES=BETA --; want "defines environment beats manifest" "$EXIT" 2
mk 'defines = ["ALPHA"]\n'; bld CYRIUS_DEFINES=BETA -- -D GAMMA; want "defines argument beats environment" "$EXIT" 4
mk "defines = ['ALPHA', \"BETA\"]\n"; bld --; want "defines: a literal and a basic string" "$EXIT" 3
[ "$FAIL" = "$x" ] && echo "  ok defines: none -> manifest ALPHA -> CYRIUS_DEFINES=BETA wins -> -D GAMMA wins over it (by the program's exit code)"

# ── defines reach `cyrius fuzz` harnesses too (6.6.18; P1: defines apply to every build) ──
# Before, only `-D` reached a harness — `[build] defines` and CYRIUS_DEFINES were read by
# `cyrius build` alone. Same precedence as the build: -D > CYRIUS_DEFINES > manifest.
x=$FAIL
mkdir -p "$W/p/fuzz"
printf 'var code = 9;\n#ifdef ALPHA\ncode = 0;\n#endif\nsyscall(60, code);\n' > "$W/p/fuzz/f.fcyr"
fz() { ( cd "$W/p" && env -u CYRIUS_DEFINES CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$@" ) > "$W/fz.out" 2>&1 || true; }
mk 'defines = ["ALPHA"]\n'
fz "$W/cyrius" fuzz
grep -qE '^  fuzz/f\.fcyr +PASS$' "$W/fz.out" || fail "fuzz: [build] defines = [\"ALPHA\"] did not reach the harness: $(grep 'f\.fcyr' "$W/fz.out")"
fz env CYRIUS_DEFINES=BETA "$W/cyrius" fuzz
grep -qE '^  fuzz/f\.fcyr +FAIL$' "$W/fz.out" || fail "fuzz: CYRIUS_DEFINES=BETA did not replace the manifest's ALPHA: $(grep 'f\.fcyr' "$W/fz.out")"
fz env CYRIUS_DEFINES=BETA "$W/cyrius" fuzz -D ALPHA
grep -qE '^  fuzz/f\.fcyr +PASS$' "$W/fz.out" || fail "fuzz: -D ALPHA did not win over CYRIUS_DEFINES: $(grep 'f\.fcyr' "$W/fz.out")"
rm -rf "$W/p/fuzz"
[ "$FAIL" = "$x" ] && echo "  ok fuzz: [build] defines reach every harness; CYRIUS_DEFINES replaces them; -D wins"

# ── NAME=VALUE is warned, from every source, on every compiling verb (6.7.22's a10, an agent default) ──
# issues/archived/2026-12-07-cli-define-name-equals-value-is-silent.md: it defines a name spelled `LEVEL=3`. The build is
# unchanged (every row keeps the default arm, 5) and the warning says so once, however many units compile.
x=$FAIL
cp "$W/p/src/main.cyr" "$W/main.keep"
mkdir -p "$W/p/fuzz" "$W/p/tests"
printf '#ifndef LEVEL\n#define LEVEL 5\n#endif\nvar code = 1;\n#if LEVEL == 5\ncode = WANT5;\n#endif\n#if LEVEL == 3\ncode = WANT3;\n#endif\n#if LEVEL == 0\ncode = 8;\n#endif\nsyscall(60, code);\n' > "$W/lv.cyr"
sed 's/WANT5/5/; s/WANT3/3/' "$W/lv.cyr" > "$W/p/src/main.cyr"
for f in fuzz/a.fcyr fuzz/b.fcyr tests/a.tcyr tests/b.tcyr; do sed 's/WANT5/0/; s/WANT3/7/' "$W/lv.cyr" > "$W/p/$f"; done
EQ="'LEVEL=3' defines a name spelled that way, not LEVEL; to give LEVEL a value, write a space for the '=': 'LEVEL 3'"
eq_says() {   # eq_says <row> <where the warning names>
    n=$(grep -cF "warn: $2: $EQ" "$W/out" || true)
    [ "$n" = 1 ] || fail "$1: $n warnings naming $2, want 1: $(grep -m1 'warn' "$W/out")"
}
mk ''; bld -- -D LEVEL=3; want "build -D LEVEL=3 keeps the default arm" "$EXIT" 5; eq_says "build -D LEVEL=3" -D
mk ''; bld -- -DLEVEL=3; want "build -DLEVEL=3 keeps the default arm" "$EXIT" 5; eq_says "build -DLEVEL=3" -D
mk ''; bld CYRIUS_DEFINES=LEVEL=3 --; want "CYRIUS_DEFINES=LEVEL=3 keeps the default arm" "$EXIT" 5; eq_says "CYRIUS_DEFINES=LEVEL=3" CYRIUS_DEFINES
mk 'defines = ["LEVEL=3"]\n'; bld --; want "[build] defines LEVEL=3 keeps the default arm" "$EXIT" 5; eq_says "[build] defines" 'cyrius.cyml [build] defines'
mk ''; bld -- -D 'LEVEL 3'; want "-D 'LEVEL 3' gives the value" "$EXIT" 3
mk ''; bld -- -D LEVEL; want "a bare -D LEVEL is 0 in #if" "$EXIT" 8
mk 'defines = ["LEVEL 3"]\n'; bld --; want "defines = [\"LEVEL 3\"] gives the value" "$EXIT" 3
grep -q 'warn: .*LEVEL' "$W/out" && fail "defines = [\"LEVEL 3\"] was warned: $(grep -m1 'warn: .*LEVEL' "$W/out")"
eqv() {   # eqv <row> <where> <manifest> <command...>: two units, both the default arm (exit 0), one warning
    row=$1; wh=$2; printf '[package]\nname = "p"\n%b' "$3" > "$W/p/cyrius.cyml"; shift 3
    RC=0; ( cd "$W/p" && env -u CYRIUS_DEFINES CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$@" ) > "$W/out" 2>&1 || RC=$?
    want "$row: both units take the default arm" "$RC" 0
    eq_says "$row" "$wh"
}
for v in test fuzz; do
    sub=tests; [ "$v" = fuzz ] && sub=fuzz
    eqv "$v -D LEVEL=3" -D '' "$W/cyrius" "$v" -D LEVEL=3 $sub
    eqv "$v -DLEVEL=3" -D '' "$W/cyrius" "$v" -DLEVEL=3 $sub
    eqv "CYRIUS_DEFINES=LEVEL=3 $v" CYRIUS_DEFINES '' env CYRIUS_DEFINES=LEVEL=3 "$W/cyrius" "$v" $sub
    eqv "[test] defines LEVEL=3 $v" 'cyrius.cyml [test] defines' '\n[test]\ndefines = ["LEVEL=3"]\n' "$W/cyrius" "$v" $sub
done
mk 'defines = ["AA;"]\n'; bld --
[ "$RC/$EXIT" = 1/none ] && grep -qF "error: a define is not a name: cyrius.cyml [build] defines: 'AA;'" "$W/out" || fail "[build] defines = [\"AA;\"] was not refused by name (rc $RC, built: $EXIT)"
mk ''; bld "CYRIUS_DEFINES=ALPHA,9X" --
[ "$RC/$EXIT" = 1/none ] && grep -qF "error: a define is not a name: CYRIUS_DEFINES: '9X'" "$W/out" || fail "CYRIUS_DEFINES=ALPHA,9X was not refused by name (rc $RC, built: $EXIT)"
cp "$W/main.keep" "$W/p/src/main.cyr"; rm -rf "$W/p/fuzz" "$W/p/tests"
[ "$FAIL" = "$x" ] && echo "  ok NAME=VALUE: warned once by name from -D, -DNAME=, CYRIUS_DEFINES and the manifest on build / test / fuzz, the build unchanged; 'LEVEL 3' sets the value; AA; and 9X refused"

# ── the CLI's own entries beat inherited ones, at any environment size (6.6.20) ──────────
# compile() APPENDED what it injects after the inherited environment, and cycc takes the FIRST
# entry of a name and (Linux `_read_env`) reads only the first 8191 bytes. So an inherited
# CYRIUS_TARGET_WIN=0 / CYRIUS_PIE=0 / CYRIUS_STRICT_PIN=0 / CYRIUS_TARGET_AGNOS=0 beat the
# argument, an inherited CYRIUS_MACHO=1 turned `--win` into a Mach-O named .exe, and past 8 KiB of
# environment every injected entry was invisible (`--win` gave an ELF, `--dce` eliminated nothing,
# a bare-metal target came out ELF32) — rc 0 every time. These rows run the REAL compiler: the
# stub's `sh` re-exports its environment, which collapses duplicate names and reorders entries,
# i.e. it would hide exactly this. The stub row at the end checks the envp itself.
x=$FAIL
mkdir -p "$W/real/bin"; ln -s "$CC" "$W/real/bin/cycc"
PAD="PAD=$(head -c 9000 /dev/zero | tr '\0' x)"
printf 'kernel;\nvar k = 1;\n' > "$W/p/src/k.cyr"
rb() {  # rb <env assignments...> -- <cli args...> : build with the REAL compiler; sets RC
    envs=""; while [ "$#" -gt 0 ] && [ "$1" != "--" ]; do envs="$envs $1"; shift; done; [ "$#" -gt 0 ] && shift
    rm -f "$W/p/o.bin"
    RC=0
    ( cd "$W/p" && env -u CYRIUS_DCE -u CYRIUS_STRICT -u CYRIUS_DEFINES -u CYRIUS_TARGET_WIN -u CYRIUS_TARGET_EFI \
        -u CYRIUS_TARGET_AGNOS -u CYRIUS_MACHO -u CYRIUS_MACHO_ARM -u CYRIUS_PIE -u CYRIUS_STRICT_PIN \
        -u CYRIUS_KERNEL -u CYRIUS_ELF64_KERNEL -u CYRIUS_BOUNDS $envs CYRIUS_HOME="$W/real" CYRIUS_RESOLVED=1 "$W/cyrius" build "$@" ) > "$W/out" 2>&1 || RC=$?
}
magic() { od -An -tx1 -N4 "$W/p/o.bin" 2>/dev/null | tr -d ' \n'; }
mk ''
rb CYRIUS_TARGET_WIN=0 -- --win src/main.cyr o.bin; want "--win beats an inherited CYRIUS_TARGET_WIN=0 (MZ)" "$(magic | cut -c1-4)" 4d5a
rb CYRIUS_MACHO=1 -- --win src/main.cyr o.bin; want "--win drops an inherited CYRIUS_MACHO=1 (MZ, not Mach-O)" "$(magic | cut -c1-4)" 4d5a
rb "$PAD" -- --win src/main.cyr o.bin; want "--win past 8 KiB of environment (MZ)" "$(magic | cut -c1-4)" 4d5a
rb CYRIUS_PIE=0 -- --pie src/main.cyr o.bin; want "--pie beats an inherited CYRIUS_PIE=0 (e_type ET_DYN)" "$(od -An -tu2 -j16 -N2 "$W/p/o.bin" 2>/dev/null | tr -d ' ')" 3
rb -- --agnos src/main.cyr o.bin; cp "$W/p/o.bin" "$W/agnos.bin" 2>/dev/null
rb -- src/main.cyr o.bin; cp "$W/p/o.bin" "$W/plain.bin" 2>/dev/null
cmp -s "$W/agnos.bin" "$W/plain.bin" && fail "--agnos: the agnos build equals the Linux build (the row cannot tell them apart)"
rb CYRIUS_TARGET_AGNOS=0 -- --agnos src/main.cyr o.bin
cmp -s "$W/p/o.bin" "$W/agnos.bin" || fail "--agnos does not beat an inherited CYRIUS_TARGET_AGNOS=0 (output is not the agnos build)"
mk 'dce = false\n'
rb "$PAD" -- --dce src/main.cyr o.bin
grep -q 'dead code eliminated' "$W/out" || fail "--dce past 8 KiB of environment: the compiler did not eliminate: $(grep 'unreachable' "$W/out" | head -1)"
mk ''
rb "$PAD" -- --target x86_64-bare-metal-elf src/k.cyr o.bin
want "a bare-metal target past 8 KiB of environment is ELF64 (EI_CLASS 2)" "$(od -An -tu1 -j4 -N1 "$W/p/o.bin" 2>/dev/null | tr -d ' ')" 2
printf '[package]\nname = "p"\ncyrius = "6.6.1"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p"\n' > "$W/p/cyrius.cyml"
rb -- src/main.cyr o.bin
[ "$RC" = 0 ] && grep -q 'drift' "$W/out" || fail "strict-pin control: a drifted pin without --strict-pin should warn and build (rc $RC)"
rb CYRIUS_STRICT_PIN=0 -- --strict-pin src/main.cyr o.bin
[ "$RC" -ne 0 ] && grep -q 'drift' "$W/out" || fail "--strict-pin does not beat an inherited CYRIUS_STRICT_PIN=0: a drifted pin built (rc $RC)"
# What the compiler RECEIVES: the injected entry FIRST, and the inherited one of the same name gone.
mk ''; bld CYRIUS_PIE=0 -- --pie
want "the child's first two environment entries are the injected ones" "$(head -2 "$W/stub.env" 2>/dev/null | tr '\n' ' ')" "CYRIUS_DCE=$DEF CYRIUS_PIE=1 "
want "the inherited CYRIUS_PIE=0 is dropped (one CYRIUS_PIE entry)" "$(grep -c '^CYRIUS_PIE=' "$W/stub.env" 2>/dev/null)" 1
[ "$FAIL" = "$x" ] && echo "  ok injected entries: --win / --pie / --agnos / --strict-pin beat an inherited =0, --win drops CYRIUS_MACHO=1, and --win / --dce / bare metal hold past 8 KiB of environment (the injected entry is FIRST, the inherited same-name one dropped)"

# ── bounds (6.7.8, C2-7): argument > environment > manifest > the entry's #bounds line ─────
# The mode is observed where it lands: the stub records the CYRIUS_BOUNDS cycc was handed, and the
# REAL cycc behind it predefines CYRIUS_BOUNDS when the mode is on — the program exits 5 with it, 0
# without. A manifest `false` is handed down as CYRIUS_BOUNDS=0, so it beats the source's `#bounds`
# (cycc's lowest rung); an environment-origin value is inherited as it is.
x=$FAIL
printf 'var code = 0;\n#ifdef CYRIUS_BOUNDS\ncode = 5;\n#endif\nsyscall(60, code);\n' > "$W/p/src/nb.cyr"
printf '#bounds\nvar code = 0;\n#ifdef CYRIUS_BOUNDS\ncode = 5;\n#endif\nsyscall(60, code);\n' > "$W/p/src/hb.cyr"
mkb() { printf '[package]\nname = "p"\n\n[build]\nentry = "src/%s.cyr"\noutput = "build/p"\n%b' "$1" "$2" > "$W/p/cyrius.cyml"; }
# brow <row> <entry nb|hb> <manifest line> <want exit> <want child CYRIUS_BOUNDS> <env...> -- <args...>
brow() {
    r=$1; e=$2; m=$3; we=$4; wb=$5; shift 5
    mkb "$e" "$m"; bld "$@"
    { [ "$RC" = 0 ] && [ "$EXIT" = "$we" ] && [ "$BND" = "$wb" ]; } \
        || { fail "bounds $r: rc $RC, exit $EXIT (want $we), the compiler got CYRIUS_BOUNDS=$BND (want $wb)"; sed 's/^/      /' "$W/out" | head -3; }
}
brow "1 default: off" nb '' 0 unset --
brow "2 the source's #bounds: on" hb '' 5 unset --
brow "3 manifest false beats #bounds (handed down as 0)" hb 'bounds = false\n' 0 0 --
brow "4 manifest true: on" nb 'bounds = true\n' 5 1 --
brow "5 env 0 beats manifest true (inherited)" nb 'bounds = true\n' 0 0 CYRIUS_BOUNDS=0 --
brow "6 env 1 beats manifest false (inherited)" hb 'bounds = false\n' 5 1 CYRIUS_BOUNDS=1 --
brow "7 --bounds beats env 0 and manifest false (the inherited 0 is REPLACED)" nb 'bounds = false\n' 5 1 CYRIUS_BOUNDS=0 -- --bounds
brow "8 env 0 beats the source's #bounds" hb '' 0 0 CYRIUS_BOUNDS=0 --
brow "9 an EMPTY CYRIUS_BOUNDS is no rung: manifest true wins (injected over it)" nb 'bounds = true\n' 5 1 CYRIUS_BOUNDS= --
mkb nb ''; bld CYRIUS_BOUNDS=true --
{ [ "$RC" -ne 0 ] && grep -q 'CYRIUS_BOUNDS must be 0 or 1 (or unset): true' "$W/out" && [ "$EXIT" = none ]; } || fail "bounds: CYRIUS_BOUNDS=true was not refused by name (rc $RC, built: $EXIT)"
mkb nb 'bounds = "yes"\n'; bld --
{ [ "$RC" -ne 0 ] && grep -q '\[build\] bounds must be true or false' "$W/out" && [ "$EXIT" = none ]; } || fail "bounds: a mistyped [build] bounds was not refused by name (rc $RC, built: $EXIT)"
mkb nb ''; bld CYRIUS_BOUNDS=0 -- --bounds
want "bounds: the child's first environment entry is the injected CYRIUS_BOUNDS=1" "$(head -1 "$W/stub.env" 2>/dev/null)" CYRIUS_BOUNDS=1
want "bounds: the inherited CYRIUS_BOUNDS=0 is dropped (one entry)" "$(grep -c '^CYRIUS_BOUNDS=' "$W/stub.env" 2>/dev/null)" 1
[ "$FAIL" = "$x" ] && echo "  ok bounds (build): 9 rung combinations — default off, #bounds on, manifest false beats it (=0), true on, env 0 / 1 beat the manifest, --bounds beats both, env 0 beats #bounds, empty env is no rung; bad values refused by name; the injected entry is FIRST"

# The other verbs that take --bounds read the same three rungs: test / run / fuzz (`tests`, removed
# at 6.7.12, was `test <dir>`: the `test --bounds bt` row below covers the directory form).
x=$FAIL
mkb nb ''
mkdir -p "$W/p/bt" "$W/p/fuzz"
printf '#ifdef CYRIUS_BOUNDS\nsyscall(60, 0);\n#endif\nsyscall(60, 1);\n' > "$W/p/bt/on.tcyr"
cp "$W/p/bt/on.tcyr" "$W/p/fuzz/on.fcyr"
# vb <cmd...>: run in the fixture project; VRC = its exit status (a test passes silently, rc 0)
vb() { VRC=0; ( cd "$W/p" && env -u CYRIUS_BOUNDS -u CYRIUS_DEFINES CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$@" ) > "$W/vb.out" 2>&1 || VRC=$?; }
vb "$W/cyrius" test --bounds bt/on.tcyr
[ "$VRC" = 0 ] || fail "bounds: cyrius test --bounds did not compile the test in the mode (rc $VRC): $(grep -E 'FAIL|error' "$W/vb.out" | head -2 | tr '\n' ' ')"
vb "$W/cyrius" test bt/on.tcyr
{ [ "$VRC" = 1 ] && grep -q 'FAIL: bt/on.tcyr (exit 1)' "$W/vb.out"; } || fail "bounds: cyrius test without --bounds (the control): rc $VRC — the test cannot tell the mode"
vb "$W/cyrius" test --bounds bt
{ [ "$VRC" = 0 ] && grep -qE '1 passed, 0 failed' "$W/vb.out"; } || fail "bounds: cyrius test --bounds <dir> did not compile in the mode (rc $VRC)"
mkb nb 'bounds = true\n'
vb "$W/cyrius" test bt/on.tcyr
[ "$VRC" = 0 ] || fail "bounds: [build] bounds = true did not reach cyrius test (rc $VRC)"
vb env CYRIUS_BOUNDS=0 "$W/cyrius" test bt/on.tcyr
[ "$VRC" = 1 ] || fail "bounds: CYRIUS_BOUNDS=0 did not beat [build] bounds = true for cyrius test (rc $VRC)"
vb "$W/cyrius" fuzz fuzz/on.fcyr
grep -qE 'on\.fcyr +PASS' "$W/vb.out" || fail "bounds: [build] bounds = true did not reach cyrius fuzz: $(grep 'on.fcyr' "$W/vb.out")"
mkb nb ''
vb "$W/cyrius" fuzz --bounds fuzz/on.fcyr
grep -qE 'on\.fcyr +PASS' "$W/vb.out" || fail "bounds: cyrius fuzz --bounds did not compile in the mode: $(grep 'on.fcyr' "$W/vb.out")"
vb "$W/cyrius" fuzz fuzz/on.fcyr
grep -qE 'on\.fcyr +FAIL' "$W/vb.out" || fail "bounds: cyrius fuzz without --bounds (the control) passed"
RRC=0; ( cd "$W/p" && env -u CYRIUS_BOUNDS CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" run --bounds bt/on.tcyr ) > "$W/vb.out" 2>&1 || RRC=$?
[ "$RRC" = 0 ] || fail "bounds: cyrius run --bounds: the program exited $RRC (want 0: compiled in the mode)"
RRC=0; ( cd "$W/p" && env -u CYRIUS_BOUNDS CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" run bt/on.tcyr ) > "$W/vb.out" 2>&1 || RRC=$?
[ "$RRC" = 1 ] || fail "bounds: cyrius run without --bounds (the control): exit $RRC (want 1)"
RRC=0; ( cd "$W/p" && env -u CYRIUS_BOUNDS CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" bench --bounds ) > "$W/vb.out" 2>&1 || RRC=$?
{ [ "$RRC" -ne 0 ] && grep -q "unknown option '--bounds'" "$W/vb.out"; } || fail "bounds: cyrius bench --bounds was not refused as an unknown option (rc $RRC)"
rm -rf "$W/p/bt" "$W/p/fuzz"
[ "$FAIL" = "$x" ] && echo "  ok bounds (verbs): test / tests / fuzz / run take --bounds and [build] bounds (CYRIUS_BOUNDS=0 beats the manifest); bench refuses --bounds"

# ── release (6.8.8, the user's E5): argument > environment > manifest > the entry's #release line ─
# The image says which build it is: src/nr.cyr and src/hr.cyr are one program, without and with the line, and a loop's sum
# is code that the pass writes another way. A manifest `false` is handed down as CYRIUS_RELEASE=0, so it beats the line.
x=$FAIL
body='fn sum(n): i64 { var s = 0; var i = 0; while (i < n) { s = s + i * 3; i = i + 1; } return s; }\nsyscall(60, sum(3));\n'
printf "# a line\n$body" > "$W/p/src/nr.cyr"; printf "#release\n$body" > "$W/p/src/hr.cyr"
mkr() { printf '[package]\nname = "p"\n\n[build]\nentry = "src/%s.cyr"\noutput = "build/p"\n%b' "$1" "$2" > "$W/p/cyrius.cyml"; }
mkr nr ''; bld --; cp "$W/p/build/p" "$W/r.plain"
bld CYRIUS_RELEASE=1 --; cp "$W/p/build/p" "$W/r.rel"
cmp -s "$W/r.plain" "$W/r.rel" && fail "release: the switch makes no other image (the rows cannot tell the two builds apart)"
# rrow <row> <entry nr|hr> <manifest line> <want plain|rel> <want child CYRIUS_RELEASE> <env...> -- <args...>
rrow() {
    r=$1; e=$2; m=$3; wi=$4; wr=$5; shift 5
    mkr "$e" "$m"; bld "$@"; im=other
    cmp -s "$W/p/build/p" "$W/r.plain" && im=plain; cmp -s "$W/p/build/p" "$W/r.rel" && im=rel
    { [ "$RC" = 0 ] && [ "$EXIT" = 9 ] && [ "$im" = "$wi" ] && [ "$REL" = "$wr" ]; } \
        || { fail "release $r: rc $RC, exit $EXIT (want 9), the $im image (want $wi), the compiler got CYRIUS_RELEASE=$REL (want $wr)"; sed 's/^/      /' "$W/out" | head -3; }
}
rrow "1 default: plain" nr '' plain unset --
rrow "2 the source's #release" hr '' rel unset --
rrow "3 manifest false beats #release (handed down as 0)" hr 'release = false\n' plain 0 --
rrow "4 manifest true" nr 'release = true\n' rel 1 --
rrow "5 env 0 beats manifest true (inherited)" nr 'release = true\n' plain 0 CYRIUS_RELEASE=0 --
rrow "6 env 1 beats manifest false (inherited)" nr 'release = false\n' rel 1 CYRIUS_RELEASE=1 --
rrow "7 --release beats env 0 and manifest false (the inherited 0 is REPLACED)" nr 'release = false\n' rel 1 CYRIUS_RELEASE=0 -- --release
rrow "8 --no-release beats env 1, manifest true and #release" hr 'release = true\n' plain 0 CYRIUS_RELEASE=1 -- --no-release
rrow "9 an EMPTY CYRIUS_RELEASE is no rung: manifest true wins" nr 'release = true\n' rel 1 CYRIUS_RELEASE= --
mkr nr ''; bld -- --release --no-release
{ [ "$RC" -ne 0 ] && grep -q -- '--release and --no-release contradict each other' "$W/out" && [ "$EXIT" = none ]; } || fail "release: --release --no-release was not refused by name (rc $RC, built: $EXIT)"
mkr nr 'release = "yes"\n'; bld --
{ [ "$RC" -ne 0 ] && grep -q '\[build\] release must be true or false' "$W/out" && [ "$EXIT" = none ]; } || fail "release: a mistyped [build] release was not refused by name (rc $RC, built: $EXIT)"
mkr nr ''; bld CYRIUS_RELEASE=true --
{ [ "$RC" -ne 0 ] && grep -q 'CYRIUS_RELEASE must be 0 or 1 (or unset): true' "$W/out" && [ "$EXIT" = none ]; } || fail "release: CYRIUS_RELEASE=true was not refused by name (rc $RC, built: $EXIT)"
pcfg > "$W/pc"; grep -qF "  build.release = false  (default: off unless the entry file's leading block has a #release line)" "$W/pc" || fail "release: --print-config's default row: $(grep 'build.release' "$W/pc")"
mkr nr 'release = true\n'; pcfg > "$W/pc"; grep -qF '  build.release = true  (manifest: [build] release)' "$W/pc" || fail "release: --print-config's manifest row: $(grep 'build.release' "$W/pc")"
# a target without the pass takes the switch and builds as without it, without a word
mkr nr ''; bld -- --win src/nr.cyr build/p; cp "$W/p/build/p" "$W/r.win"; cp "$W/out" "$W/r.out"
bld -- --win --release src/nr.cyr build/p
{ [ "$RC" = 0 ] && [ "$REL" = 1 ] && cmp -s "$W/p/build/p" "$W/r.win" && cmp -s "$W/out" "$W/r.out"; } || fail "release: build --win --release is not build --win (rc $RC, CYRIUS_RELEASE=$REL): $(diff "$W/r.out" "$W/out" | head -3 | tr '\n' ' ')"
RRC=0; ( cd "$W/p" && CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" test --release ) > "$W/vb.out" 2>&1 || RRC=$?
{ [ "$RRC" -ne 0 ] && grep -q "unknown option '--release'" "$W/vb.out"; } || fail "release: cyrius test --release was not refused as an unknown option (rc $RRC)"
[ "$FAIL" = "$x" ] && echo "  ok release (build): 9 rung combinations by the image — default plain, #release on, manifest false beats it (=0), true on, env beats the manifest, --release / --no-release beat both; bad values refused by name; --win builds as without it"

# ── refusals ────────────────────────────────────────────────────────────────────────────
x=$FAIL
mk 'dce = "yes"\n'; bld --
[ "$RC" -ne 0 ] && grep -q '\[build\] dce must be true or false' "$W/out" && [ "$EXIT" = none ] || fail "a mistyped dce was not refused by name (rc $RC, built: $EXIT)"
mk 'defines = ["A\\nB"]\n'; bld --
[ "$RC" -ne 0 ] && grep -q 'control character' "$W/out" && [ "$EXIT" = none ] || fail "a define holding a newline was not refused (rc $RC, built: $EXIT)"
[ "$FAIL" = "$x" ] && echo "  ok refusals: dce = \"yes\" and a define holding a newline are refused by name; nothing built"

# ── held / dropped / unknown ────────────────────────────────────────────────────────────
x=$FAIL
mk 'target = "aarch64"\nfeatures = ["gpu"]\noutptu = "build/typo"\n'; bld --
[ "$RC" = 0 ] && [ "$EXIT" = 0 ] || fail "held/dropped/unknown keys broke the build (rc $RC)"
grep -q 'warn: cyrius.cyml \[build\] target is HELD' "$W/out" || fail "a held [build] target was not warned by name"
grep -q 'warn: cyrius.cyml \[build\] features is DROPPED' "$W/out" || fail "a dropped [build] features was not warned by name"
grep -q 'warn: cyrius.cyml \[build\] outptu is not a known key' "$W/out" || fail "an unknown [build] key was not warned by name"
mk 'dce = false\ndefines = []\ntest = "src/main.cyr"\nmodules = []\n'; bld --
grep -q 'warn:' "$W/out" && fail "a manifest of known keys warned: $(grep 'warn:' "$W/out" | head -1)"
# the declared synonym: `src` for `entry` (cyrius itself, hisab, prakash, cyrius-doom ... write it)
printf '[package]\nname = "p"\n\n[build]\nsrc = "src/main.cyr"\noutput = "build/p"\n' > "$W/p/cyrius.cyml"; bld --
[ "$EXIT" = 0 ] || fail "[build] src did not build (rc $RC)"
grep -q 'warn:' "$W/out" && fail "the declared synonym src warned: $(grep 'warn:' "$W/out" | head -1)"
[ "$FAIL" = "$x" ] && echo "  ok warnings: held target, dropped features and a typo'd key are named; known keys and the src synonym are not"

# ── what consumers declared ─────────────────────────────────────────────────────────────
x=$FAIL
for c in ark sigil; do
    mkdir -p "$W/c/$c"; cp "tests/fixtures/manifest/consumers/$c.cyml" "$W/c/$c/cyrius.cyml"
    d=$(awk '/^---/ { exit } /^\[/ { b = ($0 ~ /^\[build\]/) } b && /^defines *=/ { sub(/^[^"]*"/, ""); sub(/".*/, ""); print; exit }' "$W/c/$c/cyrius.cyml")
    [ -n "$d" ] || { fail "$c: the fixture parse found no defines"; continue; }
    ( cd "$W/c/$c" && env -u CYRIUS_DEFINES CYRIUS_HOME="$W/stub" CYRIUS_RESOLVED=1 "$W/cyrius" build --print-config ) > "$W/c/$c.out" 2>&1
    grep -qF "  build.defines = [\"$d\"]  (manifest: [build] defines)" "$W/c/$c.out" || fail "$c: [build] defines = [\"$d\"] did not resolve"
done
[ "$FAIL" = "$x" ] && echo "  ok consumers: ark's and sigil's [build] defines (verbatim) resolve from the manifest"

[ "$FAIL" = 0 ] || exit 1
echo "PASS: build_config_precedence (dce / defines / bounds / release at every rung, for build, test, run and fuzz; strict read; refusals; held, dropped, unknown keys)"
