#!/bin/sh
# tests/gates/toolchain/cli_ships_dce.sh — 6.7.20 (the refactor pass, cbt-ship-cli-dce)
#
# The x86_64 Linux CLI every builder that SHIPS it writes is DCE-compacted (CYRIUS_DCE=1), every verb
# still runs in those bytes, and nothing else changes: no other bin, no other target.
#
# WHY. The CLI carried ~320 stdlib fns it never reaches (`note: 324 unreachable fns (50998 bytes`);
# `CYRIUS_DCE=1` drops them — ~53 KB, -8.9 % at 6.7.20 (row D1 prints the bytes it measures).
# Compaction exists for x86_64 ELF only: the PE, Mach-O and aarch64 compilers decline it (they
# NOP-fill, the same size), so their CLIs build as before.
# The builders: scripts/install.sh (`_tool_cc`, used by `_rebuild_stale` for
# --refresh-only and `_build_tool` for a source install), release.yml's x86_64 job, `cyrius pulsar`
# (row P3 of tests/gates/toolchain/cbt_self_builds_scrub_env.sh: its CLI compile alone gets
# CYRIUS_DCE=1), both cyriusly setups — and the check driver, so the rows that run the CLI run the
# shipped bytes (cli_args_never_dropped.sh builds it the same way).
#
# ROWS (a Linux x86_64 host; elsewhere a named SKIP, exit 77 — compaction is that target's alone)
#   D1  `CYRIUS_DCE=1 cycc < cbt/cyrius.cyr` reports the eliminated bytes and is >= 20,000 B smaller
#       than the plain build.
#   D2  every verb main() dispatches (derived as cli_args_never_dropped.sh axis 0 derives it, floor
#       30): `cyrius <verb> --help` prints the same stdout and stderr with the same rc from the
#       compacted and the plain CLI; and build / run / test / deps in a throwaway project and
#       CYRIUS_HOME do the same (outputs with timings masked, the files they write).
#   D3  install.sh: `_tool_cc` (the function itself, run over a logging stub ./build/cycc) hands
#       CYRIUS_DCE=1 to the cyrius bin on ARCH=x86_64 OS_SUFFIX=linux and nothing to cyrfmt there or
#       to the CLI on aarch64 linux / x86_64 macos; `_rebuild_stale` and `_build_tool` both pipe
#       through it and keep no `| ./build/cycc >` of their own.
#   D4  release.yml: every line building cbt/cyrius.cyr with ./build/cycc (the x86_64 compiler)
#       names CYRIUS_DCE=1 (floor 1); the aarch64 job's line (./build/cycc_aarch64) names none.
#   D5  the setups' tool loops, extracted and run over the stub with CYRIUS_DCE=1 INHERITED: the
#       compiled cyriusly (programs/cyriusly.cyr `_cmd_setup`'s build line, its string literal
#       unescaped) and the shell twin (scripts/cyriusly) build the CLI with CYRIUS_DCE=1 here and
#       cyrfmt with none.
#   D6  the check driver: `--tool-path cyrius` / `--tool-path cyrfmt` in a tree whose build/cycc is
#       a logging wrapper over the real compiler — the cbt/cyrius.cyr compile saw CYRIUS_DCE=1, the
#       cyrfmt one none.
#
# MUTATION LEDGER (each measured RED on a scratch copy of the tree, 2026-12-13):
#   MS1 `_tool_cc` builds the CLI without CYRIUS_DCE=1                      -> RED D3
#   MS2 `_rebuild_stale` back on a bare `| ./build/cycc >`                   -> RED D3
#   MS3 release.yml's x86_64 CLI line without CYRIUS_DCE=1                  -> RED D4
#   MS4 the compiled setup's CLI build without `CYRIUS_DCE=$_d`              -> RED D5
#   MS5 the shell twin's CLI build without CYRIUS_DCE                       -> RED D5
#   MS6 the check driver's `_tool_build` hands the CLI an empty environment -> RED D6
#   MS7 (cbt_self_builds_scrub_env.sh) pulsar without `_cfg_dce_inject = 1`  -> RED P3 there
set -u
G=cli_ships_dce
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G — no compiler at $CC"; exit 1; }
if [ "$(uname -s)-$(uname -m)" != Linux-x86_64 ]; then
    echo "SKIP: $G — DCE compaction (and so the shipped-CLI recipe) is x86_64 Linux's alone; this host is $(uname -s)-$(uname -m)"
    exit 77
fi
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }
V=$(tr -d '[:space:]' < VERSION)
unset CYRIUS_DCE CYRIUS_PIE CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE

# ── D1: the compacted CLI ─────────────────────────────────────────────────────────────────────────
"$CC" < cbt/cyrius.cyr > "$T/plain" 2> "$T/plain.err" || { echo "FAIL: $G — cbt/cyrius.cyr does not build"; exit 1; }
CYRIUS_DCE=1 "$CC" < cbt/cyrius.cyr > "$T/dce" 2> "$T/dce.err" || { echo "FAIL: $G — cbt/cyrius.cyr does not build under CYRIUS_DCE=1"; exit 1; }
chmod +x "$T/plain" "$T/dce"
ps=$(wc -c < "$T/plain" | tr -d ' '); ds=$(wc -c < "$T/dce" | tr -d ' ')
el=$(sed -n 's/^note: \([0-9]*\) bytes of dead code eliminated$/\1/p' "$T/dce.err")
if [ -n "$el" ] && [ "$ds" -gt 100000 ] && [ $((ps - ds)) -ge 20000 ]; then
    ok "D1 CYRIUS_DCE=1 compacts the CLI: $ps -> $ds B ($el B of dead code eliminated)"
else bad "D1 the compacted CLI is $ds B against $ps B plain, eliminated '${el:-none}' — no compaction (floor 20,000 B)"; fi

# ── D2: every verb runs in the compacted bytes ────────────────────────────────────────────────────
VERBS=$(awk '
    /^fn main\(\): i64 \{/ { inmain = 1 }
    inmain && /AUTO_DEPS_VERBS BEGIN/ { skip = 1 }
    inmain && /AUTO_DEPS_VERBS END/   { skip = 0; next }
    inmain && !skip {
        t = $0
        while (match(t, /streq\(cmd, "[^"]*"\)/)) {
            v = substr(t, RSTART, RLENGTH)
            sub(/^streq\(cmd, "/, "", v); sub(/"\)$/, "", v)
            print v
            t = substr(t, RSTART + RLENGTH)
        }
    }
' cbt/cyrius.cyr | LC_ALL=C sort -u)
NV=$(printf '%s\n' "$VERBS" | grep -c . || true)
H="$T/home"; mkdir -p "$H/versions/$V/bin" "$H/versions/$V/lib"
cp -r lib/. "$H/versions/$V/lib/"
cp "$CC" "$H/versions/$V/bin/cycc"
printf '%s\n' "$V" > "$H/current"; ln -s "$H/versions/$V/bin" "$H/bin"; ln -s "$H/versions/$V/lib" "$H/lib"
mask() { sed -E -e 's/[0-9]+(\.[0-9]+)? ?(ms|us|µs|s)\b/N\2/g' -e "s#$T#T#g" "$1"; }
run2() {   # $1 tag, $2 dir, rest = cyrius args: run both CLIs from a fresh copy of $2; 0 when alike
    tag=$1; d=$2; shift 2
    for c in plain dce; do
        rm -rf "$T/w_$c"; cp -r "$d" "$T/w_$c"
        rc=0; ( cd "$T/w_$c" && CYRIUS_HOME="$H" HOME="$T/hh" timeout 120 "$T/$c" "$@" ) > "$T/o_$c" 2> "$T/e_$c" < /dev/null || rc=$?
        echo "$rc" > "$T/r_$c"
        ( cd "$T/w_$c" && find . -type f | LC_ALL=C sort | xargs -r md5sum ) > "$T/f_$c"
    done
    mask "$T/o_plain" > "$T/o_plain.m"; mask "$T/o_dce" > "$T/o_dce.m"
    mask "$T/e_plain" > "$T/e_plain.m"; mask "$T/e_dce" > "$T/e_dce.m"
    cmp -s "$T/o_plain.m" "$T/o_dce.m" && cmp -s "$T/e_plain.m" "$T/e_dce.m" \
        && cmp -s "$T/r_plain" "$T/r_dce" && cmp -s "$T/f_plain" "$T/f_dce"
}
mkdir -p "$T/hh" "$T/empty"
nd=0; nh=0
for v in $VERBS; do
    nh=$((nh + 1))
    run2 help "$T/empty" "$v" --help || { nd=$((nd + 1)); bad "D2 cyrius $v --help differs: rc $(cat "$T/r_plain") / $(cat "$T/r_dce"), first stdout line '$(head -n 1 "$T/o_dce")'"; }
done
if [ "$NV" -ge 30 ] && [ "$nd" = 0 ]; then ok "D2 all $NV derived verbs: --help alike from both CLIs (floor 30)"
elif [ "$NV" -lt 30 ]; then bad "D2 the verb derivation found $NV verbs (floor 30) — it is blind"; fi
P="$T/proj"; mkdir -p "$P/src" "$P/tests"
printf '[package]\nname = "dcep"\nversion = "0.1.0"\ncyrius = "%s"\n\n[deps]\nstdlib = ["string", "fmt", "alloc"]\n' "$V" > "$P/cyrius.cyml"
printf 'fn main(): i64 {\n    println("dce probe");\n    return 7;\n}\nvar r = main();\nsyscall(60, r);\n' > "$P/src/main.cyr"
printf 'include "lib/assert.cyr"\nassert_eq(1 + 1, 2, "sum");\nvar r = assert_summary();\n' > "$P/tests/t.tcyr"
# `deps` from the bare project; the rest from the project it resolved (lib/ + cyrius.lock in place)
d2=$P; av=""
for cmd in "deps" "deps --verify" "build src/main.cyr build/m" "run src/main.cyr" "test tests/t.tcyr"; do
    # shellcheck disable=SC2086
    if run2 "$cmd" "$d2" $cmd; then ok "D2 cyrius $cmd: the same outputs, rc $(cat "$T/r_dce") and files from both CLIs"
    else bad "D2 cyrius $cmd differs: rc $(cat "$T/r_plain") / $(cat "$T/r_dce"); $(diff "$T/o_plain.m" "$T/o_dce.m" | head -3 | tr '\n' ' ')"; fi
    case "$cmd" in
        deps) rm -rf "$T/proj2"; cp -r "$T/w_dce" "$T/proj2"; d2="$T/proj2"
              [ -f "$T/proj2/cyrius.lock" ] && [ -f "$T/proj2/lib/fmt.cyr" ] || av="$av; deps wrote no lock / lib" ;;
        run*) grep -q '^dce probe$' "$T/o_dce" || av="$av; run printed no 'dce probe'" ;;
        test*) [ "$(cat "$T/r_dce")" = 0 ] && grep -q '1 passed' "$T/o_dce" || av="$av; the test did not pass" ;;
    esac
done
if [ -z "$av" ]; then ok "D2 anti-vacuous: deps wrote lib/ and the lock, the program printed its line, the test passed"
else bad "D2 the probe project did not run through${av}"; fi

# A logging stub compiler: one line per compile, "<first source line> DCE=<value>", then a byte.
mkstub() {   # $1 dir (gets build/cycc), $2 log
    mkdir -p "$1/build"
    printf '#!/bin/sh\nPATH=/usr/bin:/bin\nl=$(head -n 1)\necho "$l DCE=${CYRIUS_DCE-unset}" >> "%s"\necho x\n' "$2" > "$1/build/cycc"
    chmod +x "$1/build/cycc"
}
seen() { grep -F "$2 DCE=" "$1" 2> /dev/null | sed 's/.* DCE=/DCE=/' | sort -u | paste -sd'|' -; }

# ── D3: install.sh ────────────────────────────────────────────────────────────────────────────────
FN=$(sed -n '/^_tool_cc() {$/,/^}$/p' scripts/install.sh)
if [ -z "$FN" ]; then bad "D3 scripts/install.sh defines no top-level _tool_cc() — the CLI builders moved; re-point this row"
else
    X="$T/x3"; mkstub "$X" "$T/x3.log"; echo '# cli' > "$T/cli.src"; echo '# fmt' > "$T/fmt.src"
    for c in "cyrius x86_64 linux cli" "cyrfmt x86_64 linux fmt" "cyrius aarch64 linux cli" "cyrius x86_64 macos cli"; do
        set -- $c
        : > "$T/x3.log"
        ( cd "$X" && ARCH=$2; OS_SUFFIX=$3; eval "$FN"; _tool_cc "$1" < "$T/$4.src" > /dev/null )
        want="DCE=unset"; [ "$1-$2-$3" = cyrius-x86_64-linux ] && want="DCE=1"
        got=$(sed 's/.* DCE=/DCE=/' "$T/x3.log")
        if [ "$got" = "$want" ]; then ok "D3 _tool_cc $1 on $2 $3: $got"
        else bad "D3 _tool_cc $1 on $2 $3: $got, want $want"; fi
    done
fi
for f in _rebuild_stale _build_tool; do
    body=$(awk -v f="$f" '$0 ~ "^    " f "\\(\\) \\{$" { on = 1 } on { print } on && /^    \}$/ { exit }' scripts/install.sh)
    if [ -z "$body" ]; then bad "D3 scripts/install.sh has no $f() — re-point this row"; continue; fi
    if printf '%s\n' "$body" | grep -q '| _tool_cc "$target" >' && ! printf '%s\n' "$body" | grep -q '| \./build/cycc >'; then
        ok "D3 install.sh $f builds through _tool_cc"
    else bad "D3 install.sh $f does not build through _tool_cc (or keeps a bare | ./build/cycc >)"; fi
done

# ── D4: release.yml ───────────────────────────────────────────────────────────────────────────────
RY=.github/workflows/release.yml
n4=0
while IFS= read -r l; do
    n4=$((n4 + 1))
    case "$l" in *CYRIUS_DCE=1*) ok "D4 release.yml builds the x86_64 CLI compacted: $(printf '%s' "$l" | sed 's/^ *//' | cut -c1-70)" ;;
                 *) bad "D4 release.yml builds the x86_64 CLI without CYRIUS_DCE=1: $(printf '%s' "$l" | sed 's/^ *//')" ;; esac
done <<EOF
$(grep -E 'cbt/cyrius\.cyr' "$RY" | grep -E '\./build/cycc[^_a-z0-9-]' | grep -v '^[[:space:]]*#')
EOF
[ "$n4" -ge 1 ] || bad "D4 no release.yml line builds cbt/cyrius.cyr with ./build/cycc (floor 1) — the scan is blind"
if grep -E 'cbt/cyrius\.cyr' "$RY" | grep -E 'build/cycc_aarch64' | grep -q CYRIUS_DCE; then
    bad "D4 release.yml's aarch64 CLI line names CYRIUS_DCE (aarch64 declines compaction: it would only NOP-fill)"
elif grep -E 'cbt/cyrius\.cyr' "$RY" | grep -q 'build/cycc_aarch64'; then ok "D4 the aarch64 job's CLI builds as before (no CYRIUS_DCE)"
else bad "D4 release.yml has no aarch64 CLI line — re-point this row"; fi

# ── D5: the two setups ────────────────────────────────────────────────────────────────────────────
mksetup() {   # $1 dir
    mkstub "$1" "$1.log"; mkdir -p "$1/cbt" "$1/programs"
    printf '[release]\nbins = ["cycc", "cyrius", "cyrfmt"]\n' > "$1/cyrius.cyml"
    echo '# cli' > "$1/cbt/cyrius.cyr"; echo '# fmt' > "$1/programs/cyrfmt.cyr"
}
CMD=$(sed -n 's/^    var build_cmd = "\(.*\)";$/\1/p' programs/cyriusly.cyr | sed 's/\\\(.\)/\1/g')
if [ -z "$CMD" ]; then bad "D5 programs/cyriusly.cyr has no build_cmd literal — re-point this row"
else
    mksetup "$T/s1"
    ( cd "$T/s1" && CYRIUS_DCE=1 sh -c "$CMD" ) > /dev/null 2>&1
    a=$(seen "$T/s1.log" '# cli'); b=$(seen "$T/s1.log" '# fmt')
    if [ "$a $b" = "DCE=1 DCE=unset" ]; then ok "D5 the compiled setup builds the CLI with CYRIUS_DCE=1 and cyrfmt with none (an inherited =1 dropped)"
    else bad "D5 the compiled setup: the CLI '$a', cyrfmt '$b' (want DCE=1 / DCE=unset)"; fi
fi
TW=$(awk '/^        _built=0$/ { on = 1 } on { print } on && /built \$_built tool\(s\)/ { exit }' scripts/cyriusly)
if [ -z "$TW" ]; then bad "D5 scripts/cyriusly has no setup tool loop — re-point this row"
else
    mksetup "$T/s2"
    ( cd "$T/s2" && CYRIUS_DCE=1; export CYRIUS_DCE
      unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_COVERAGE CYRIUS_COVERAGE_FILE CYRIUS_DCE CYRIUS_PIE
      _BINS="cycc cyrius cyrfmt"; _CROSS_BINS=""; eval "$TW" ) > /dev/null 2>&1
    a=$(seen "$T/s2.log" '# cli'); b=$(seen "$T/s2.log" '# fmt')
    if [ "$a $b" = "DCE=1 DCE=unset" ]; then ok "D5 the shell twin's setup builds the CLI with CYRIUS_DCE=1 and cyrfmt with none"
    else bad "D5 the shell twin's setup: the CLI '$a', cyrfmt '$b' (want DCE=1 / DCE=unset)"; fi
fi

# ── D6: the check driver ──────────────────────────────────────────────────────────────────────────
( cat programs/checks/main.cyr | "$CC" > "$T/drv" 2> "$T/drv.err" ) || { bad "D6 the check driver does not compile"; }
if [ -s "$T/drv" ]; then
    chmod +x "$T/drv"
    R="$T/tree"; mkdir -p "$R/build" "$T/rt"
    for e in "$ROOT"/* "$ROOT"/.[!.]*; do
        [ -e "$e" ] || continue
        b=$(basename "$e")
        case "$b" in build|.git) continue ;; esac
        ln -s "$e" "$R/$b"
    done
    # a wrapper over the real compiler: it logs the first source line and CYRIUS_DCE (the driver
    # hands its compiles a bare environment, so every path is baked in), then compiles for real
    printf '#!/bin/sh\nPATH=/usr/bin:/bin\nf="%s/in.$$"\ncat > "$f"\necho "$(head -n 1 "$f") DCE=${CYRIUS_DCE-unset}" >> "%s"\n"%s" < "$f"\nr=$?\nrm -f "$f"\nexit $r\n' \
        "$T" "$T/d6.log" "$CC" > "$R/build/cycc"
    chmod +x "$R/build/cycc"
    for t in cyrius cyrfmt; do
        ( cd "$R" && HOME="$T/hh" TMPDIR="$T/rt" timeout 300 "$T/drv" --tool-path "$t" ) > "$T/d6_$t" 2>&1 || true
    done
    a=$(seen "$T/d6.log" '# cyrius — Cyrius Build Tool'); b=$(seen "$T/d6.log" '# cyrfmt — Cyrius code formatter')
    if [ "$a $b" = "DCE=1 DCE=unset" ]; then ok "D6 the check driver builds the CLI with CYRIUS_DCE=1 and cyrfmt with none"
    else bad "D6 the check driver: the CLI compile '${a:-never ran}', cyrfmt '${b:-never ran}' (want DCE=1 / DCE=unset)"; fi
fi

echo ""
if [ "$fail" -gt 0 ]; then echo "FAIL: $G — $fail of $((pass + fail)) row(s) red"; exit 1; fi
echo "PASS: $G ($pass rows: the shipped x86_64 Linux CLI is compacted by every builder, and runs every verb as the plain build does)"
exit 0
