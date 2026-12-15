#!/bin/sh
# manifest_one_reader.sh — 6.6.17 (P1 item 2). Every [build] / [package] / [sections] read in the
# CLI goes through ONE reader (cbt/manifest.cyr) that reads the WHOLE manifest and parses values
# as TOML.
#
# THE DEFECTS (measured on 6.6.16): each key family had its own capped scanner — [build] and every
# [package] key at 32,767 bytes, `_auto_deps` at 65,535, publish at 4,095 — so a `[build]` at byte
# 44,000 made `cyrius build` print its usage and exit 1 with the keys right there; a single-quoted
# value read as absent; a line inside a multi-line array that began with `[` ended the section; a
# `[build]` written in the CYML body (prose after `---`) was read as configuration; `cyrius
# package` read the manifest and used nothing from it (always src/main.cyr -> build/main).
#
# AXES (each builds and RUNS what the manifest declares, so the expected value is the program's
# exit code, not the reader's say-so)
#   1. [build] starting past byte 65,536 — a bare `cyrius build` builds it.
#   2. a [build] key AFTER a multi-line array whose inner line starts with `[`.
#   3. TOML values: a literal string ('…', no escapes) and a basic string with a \u escape.
#   4. a [build] in the CYML body is NOT configuration (usage, non-zero exit).
#   5. [package] version past byte 65,536 reaches the program as CYRIUS_PKG_VERSION.
#   6. `cyrius package` compiles [build] entry into [build] output.
#   7. a manifest past 16 MiB is refused BY NAME (non-zero exit), not truncated.
#   8. STATIC: no fixed-cap read of a manifest path is left in cbt/ (self-tested on the old body).
#   9. (6.6.20, CBTB-06) a value that never closes — an array, an inline table, a `"""` string, an
#      array with a missing quote (`["a, "b"]`) — is REFUSED by name, key and line, by `cyrius build`
#      and `cyrius deps` alike. On 6.6.17-6.6.19 it ran to the end of the header and the walker
#      stepped past every later table: `[build] defines` after it was dropped from a build that
#      exited 0, while `cyrius deps` (a byte scanner) still vendored the [deps] the build could not
#      see. Anti-over-reach: a header whose last byte is a closing `]` right before `---`, and a
#      manifest with no trailing newline (9 live ecosystem manifests end that way), still build.
#  10. (6.6.20, CBTB-09) a leading UTF-8 byte-order mark (EF BB BF) is stepped over: `[package]` on
#      the first line is read (name / version / the toolchain pin in --print-config, and version
#      reaches the program as CYRIUS_PKG_VERSION), and a TRANSITIVE dep manifest whose first line
#      is `[deps.X]` behind a BOM still resolves X. Before, both read as absent without a word.
#  11. (6.7.21) cyriusly (programs/cyriusly.cyr) carries the same rule for `[package] cyrius`: `use`
#      names the pin the CLI RUNS and `use 4.5.6` rewrites exactly that key, so the CLI then runs
#      4.5.6 and every other byte is kept — 19 shapes against a marker store. Its own scanners
#      matched `[package]` anywhere (an earlier string, the CYML body), stopped at a nested array's
#      `[` line, took a `cyrius =` line inside a `"""` string, and never read a quoted key, a second
#      [package] table, an escaped pin or the legacy cyrius.toml; `use 4.5.6` rewrote a key the CLI
#      does not read ("Pinned", the pin unchanged), left a multi-line pin's tail behind, and wrote
#      `[package]cyrius = "4.5.6"` after a final `[package]` with no newline (the pin dropped).
#      Mutations (measured 2026-12-14, CYRIUS_GATE_CYRIUSLY): the 45c7a088c cyriusly -> 11 of the
#      19 shapes red (the 8 green: a BOM, a BOM with no pin, the header's last line x3, 3 controls);
#      the span not run to the raw line end -> the 2 header's-last-line rows (a blank line before
#      `---`); no newline led in before an insert at EOF -> the no-trailing-newline [package] row.
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: manifest_one_reader: no compiler at $CC"; exit 77; }
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: manifest_one_reader: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$W"' EXIT
FAIL=0
fail() { echo "  FAIL: $*"; FAIL=1; }
"$CC" < cbt/cyrius.cyr > "$W/cyrius" 2> "$W/build.err" || { echo "FAIL: manifest_one_reader: cbt/cyrius.cyr does not build"; tail -3 "$W/build.err"; exit 1; }
chmod +x "$W/cyrius"
# The tree's compiler beside the CLI, so `cyrius build` in a scratch project compiles with it.
mkdir -p "$W/home/bin"; cp "$CC" "$W/home/bin/cycc"
cli() { ( cd "$1" && shift && CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 "$W/cyrius" "$@" ); }
pad() { awk -v n="$1" 'BEGIN { for (i = 0; i < n; i++) printf "pad_%06d = \"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"\n", i }'; }
mkproj() { mkdir -p "$W/$1/src"; printf 'fn main(): i64 { return %s; }\nvar r = main();\nsyscall(60, r);\n' "$2" > "$W/$1/src/main.cyr"; }
runs() { [ -x "$1" ] || { echo none; return; }; rc=0; "$1" > /dev/null 2>&1 || rc=$?; echo "$rc"; }

# ── axis 1: [build] past 64 KiB ─────────────────────────────────────────────────────────
mkproj a1 41
{ printf '[package]\nname = "a1"\n\n[notes]\n'; pad 1800; printf '\n[build]\nentry = "src/main.cyr"\noutput = "build/late"\n'; } > "$W/a1/cyrius.cyml"
off=$(awk '/^\[build\]$/ { print o; exit } { o += length($0) + 1 }' "$W/a1/cyrius.cyml")
[ "$off" -gt 65536 ] || { echo "FAIL: manifest_one_reader: axis-1 fixture puts [build] at byte $off (must be past 65,536)"; exit 1; }
cli "$W/a1" build > "$W/a1.out" 2>&1
[ "$(runs "$W/a1/build/late")" = 41 ] && echo "  ok axis 1: a [build] at byte $off is read (bare cyrius build built and ran it)" \
    || { fail "axis 1: a [build] at byte $off was not read:"; tail -3 "$W/a1.out" | sed 's/^/      /'; }

# ── axis 2: a key after a nested multi-line array ───────────────────────────────────────
mkproj a2 42
printf '[package]\nname = "a2"\n\n[build]\nmatrix = [\n    ["x86_64", "linux"],\n    ["aarch64", "macos"],\n]\nentry = "src/main.cyr"\noutput = "build/nested"\n' > "$W/a2/cyrius.cyml"
cli "$W/a2" build > "$W/a2.out" 2>&1
[ "$(runs "$W/a2/build/nested")" = 42 ] && echo "  ok axis 2: a key after a multi-line array whose inner line starts with [ is read" \
    || { fail "axis 2: the line inside the array was taken for a section header:"; tail -3 "$W/a2.out" | sed 's/^/      /'; }

# ── axis 3: literal and escaped strings ─────────────────────────────────────────────────
mkproj a3 43
printf "[build]\nentry = 'src/main.cyr'\noutput = \"build/esc\\\\u0041\"\n" > "$W/a3/cyrius.cyml"
grep -q "^entry = 'src/main.cyr'\$" "$W/a3/cyrius.cyml" && grep -q '^output = "build/esc\\u0041"$' "$W/a3/cyrius.cyml" \
    || { echo "FAIL: manifest_one_reader: axis-3 fixture is not what it means to be:"; cat "$W/a3/cyrius.cyml"; exit 1; }
cli "$W/a3" build > "$W/a3.out" 2>&1
[ "$(runs "$W/a3/build/escA")" = 43 ] && echo "  ok axis 3: entry = '…' (a TOML literal string) and \\u0041 in a basic string read as TOML" \
    || { fail "axis 3: literal / escaped string not read as TOML (built: $(ls "$W/a3/build" 2>/dev/null | tr '\n' ' ')):"; tail -3 "$W/a3.out" | sed 's/^/      /'; }

# ── axis 4: the CYML body is prose ──────────────────────────────────────────────────────
mkproj a4 44
printf '[package]\nname = "a4"\n---\n\n# Notes\n\n[build]\nentry = "src/main.cyr"\noutput = "build/from_body"\n' > "$W/a4/cyrius.cyml"
rc=0; cli "$W/a4" build > "$W/a4.out" 2>&1 || rc=$?
if [ "$rc" -ne 0 ] && [ ! -e "$W/a4/build/from_body" ]; then echo "  ok axis 4: a [build] in the CYML body is not configuration (rc $rc, nothing built)"
else fail "axis 4: the CYML body was read as configuration (rc $rc)"; fi

# ── axis 5: [package] version past 64 KiB -> CYRIUS_PKG_VERSION ─────────────────────────
mkdir -p "$W/a5/src"
printf 'syscall(1, 1, CYRIUS_PKG_VERSION, 5);\nsyscall(60, 0);\n' > "$W/a5/src/main.cyr"
{ printf '[notes]\n'; pad 1800; printf '\n[package]\nname = "a5"\nversion = "4.5.6"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/ver"\n'; } > "$W/a5/cyrius.cyml"
cli "$W/a5" build > "$W/a5.out" 2>&1
got=$( [ -x "$W/a5/build/ver" ] && "$W/a5/build/ver" 2>/dev/null )
[ "$got" = "4.5.6" ] && echo "  ok axis 5: a [package] version past byte 65,536 reaches the program as CYRIUS_PKG_VERSION" \
    || { fail "axis 5: CYRIUS_PKG_VERSION is '$got', expected 4.5.6:"; tail -3 "$W/a5.out" | sed 's/^/      /'; }

# ── axis 6: cyrius package builds what [build] declares ─────────────────────────────────
mkdir -p "$W/a6/programs"
printf 'fn main(): i64 { return 46; }\nvar r = main();\nsyscall(60, r);\n' > "$W/a6/programs/app.cyr"
printf '[package]\nname = "a6"\n\n[build]\nentry = "programs/app.cyr"\noutput = "build/app"\n' > "$W/a6/cyrius.cyml"
cli "$W/a6" package > "$W/a6.out" 2>&1
[ "$(runs "$W/a6/build/app")" = 46 ] && echo "  ok axis 6: cyrius package compiled [build] entry into [build] output" \
    || { fail "axis 6: cyrius package ignored [build] (built: $(ls "$W/a6/build" 2>/dev/null | tr '\n' ' ')):"; tail -3 "$W/a6.out" | sed 's/^/      /'; }

# ── axis 7: past 16 MiB -> refused by name ──────────────────────────────────────────────
mkproj a7 47
{ printf '[build]\nentry = "src/main.cyr"\noutput = "build/huge"\n'; head -c 16777216 /dev/zero | tr '\0' '#'; } > "$W/a7/cyrius.cyml"
rc=0; cli "$W/a7" build > "$W/a7.out" 2>&1 || rc=$?
if [ "$rc" -ne 0 ] && grep -q 'larger than 16 MiB' "$W/a7.out" && [ ! -e "$W/a7/build/huge" ]; then
    echo "  ok axis 7: a $(wc -c < "$W/a7/cyrius.cyml" | tr -d ' ')-byte manifest is refused by name (rc $rc)"
else fail "axis 7: a manifest past 16 MiB was not refused by name (rc $rc): $(head -2 "$W/a7.out" | tr '\n' ' ')"; fi
rm -f "$W/a7/cyrius.cyml"

# ── axis 8: STATIC — no fixed-cap manifest read left in cbt/ ────────────────────────────
capped() { grep -nE 'file_read_all\((("cyrius\.(cyml|toml)")|mf|_manifest|_ad_manifest|_pkg_manifest|_tm)[ ]*,' "$@"; }
printf '    var buf = alloc(32768);\n    var n = file_read_all("cyrius.cyml", buf, 32767);\n    var n2 = file_read_all(_ad_manifest, buf, 65535);\n' > "$W/old.cyr"
[ "$(capped "$W/old.cyr" | wc -l | tr -d ' ')" = 2 ] || fail "axis 8 self-test: the detector does not see the two pre-6.6.17 reads"
left=$(capped $(find cbt -name '*.cyr' | LC_ALL=C sort) || true)
[ -z "$left" ] && echo "  ok axis 8: no fixed-cap read of a manifest path in cbt/ (detector self-tested)" \
    || fail "axis 8: a manifest is still read through a fixed cap: $left"

# ── axis 9: a value that never closes is refused by name ────────────────────────────────
mkdir -p "$W/a9/src"
printf 'fn main(): i64 {\n#ifdef FEATURE\nreturn 7;\n#endif\nreturn 3;\n}\nvar r = main();\nsyscall(60, r);\n' > "$W/a9/src/main.cyr"
TQ='"""'
A9=0
fail9() { fail "$@"; A9=1; }
# unclosed <label> <line 3 of the manifest> <expected "cyrius.cyml:N: <key>" text>
unclosed() {
    printf '[package]\nname = "a9"\n%s\n\n[build]\nentry = "src/main.cyr"\noutput = "build/u"\ndefines = ["FEATURE"]\n' "$2" > "$W/a9/cyrius.cyml"
    rm -rf "$W/a9/build"
    rc=0; cli "$W/a9" build src/main.cyr build/u > "$W/a9.out" 2>&1 || rc=$?
    [ "$rc" -ne 0 ] || fail9 "axis 9 $1: cyrius build exited 0 (the program exits $(runs "$W/a9/build/u"); 7 = the define after the break was read)"
    [ -e "$W/a9/build/u" ] && fail9 "axis 9 $1: a refused manifest still built build/u"
    grep -qF "error: $3 opens a value that never closes" "$W/a9.out" || fail9 "axis 9 $1: no '$3 opens a value that never closes' refusal: $(head -2 "$W/a9.out" | tr '\n' ' ')"
}
unclosed "array"         'modules = ["src/main.cyr"'    'cyrius.cyml:3: [package] modules'
unclosed "inline table"  'meta = { a = "b"'             'cyrius.cyml:3: [package] meta'
unclosed "triple string" "description = ${TQ}"         'cyrius.cyml:3: [package] description'
unclosed "missing quote" 'keywords = ["a, "b"]'         'cyrius.cyml:3: [package] keywords'
# `cyrius deps` reads through the same reader: it refuses too, instead of vendoring what build cannot see
printf '[package]\nname = "a9"\nkeywords = ["a", "b"\n\n[deps]\nstdlib = ["string"]\n' > "$W/a9/cyrius.cyml"
rm -rf "$W/a9/lib"
rc=0; cli "$W/a9" deps > "$W/a9.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] && grep -qF 'error: cyrius.cyml:3: [package] keywords opens a value that never closes' "$W/a9.out" \
    || fail9 "axis 9 deps: cyrius deps did not refuse the same manifest by name (rc $rc): $(head -2 "$W/a9.out" | tr '\n' ' ')"
[ -e "$W/a9/lib/string.cyr" ] && fail9 "axis 9 deps: cyrius deps vendored [deps] from a manifest the build refuses"
# anti-over-reach: a closing `]` as the header's LAST byte (right before `---`), and no trailing newline
printf '[package]\nname = "a9"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/c1"\ndefines = ["FEATURE"]\n---\nprose with [ an open bracket\n' > "$W/a9/cyrius.cyml"
rm -rf "$W/a9/build"; cli "$W/a9" build > "$W/a9.out" 2>&1
[ "$(runs "$W/a9/build/c1")" = 7 ] || fail9 "axis 9 closed-before-body: a header ending in a closed array was refused or misread: $(head -2 "$W/a9.out" | tr '\n' ' ')"
printf '[package]\nname = "a9"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/c2"\ndefines = ["FEATURE"]' > "$W/a9/cyrius.cyml"
rm -rf "$W/a9/build"; cli "$W/a9" build > "$W/a9.out" 2>&1
[ "$(runs "$W/a9/build/c2")" = 7 ] || fail9 "axis 9 no trailing newline: a manifest ending in a closed array with no newline was refused or misread: $(head -2 "$W/a9.out" | tr '\n' ' ')"
[ "$A9" = 0 ] && echo "  ok axis 9: an unclosed array / inline table / \"\"\" string / missing quote is refused by name, key and line (build and deps); a header ending in ] and a file with no newline build"

# ── axis 10: a leading UTF-8 BOM is not part of the TOML ────────────────────────────────
A10=0
fail10() { fail "$@"; A10=1; }
mkdir -p "$W/a10/src"
printf 'syscall(1, 1, CYRIUS_PKG_VERSION, 5);\nsyscall(60, 0);\n' > "$W/a10/src/main.cyr"
V=$(tr -d '[:space:]' < VERSION)
printf '\357\273\277[package]\nname = "bom"\nversion = "7.8.9"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/bom"\n' "$V" > "$W/a10/cyrius.cyml"
[ "$(head -c 3 "$W/a10/cyrius.cyml" | od -An -tx1 | tr -d ' \n')" = efbbbf ] || fail10 "axis 10 fixture: the manifest does not start with EF BB BF"
cli "$W/a10" build --print-config > "$W/a10.out" 2>&1
grep -qF 'package.name = "bom"  (manifest: [package] name)' "$W/a10.out" || fail10 "axis 10: [package] name behind a BOM is not read: $(grep package.name "$W/a10.out")"
grep -qF "package.cyrius = \"$V\"  (manifest: [package] cyrius)" "$W/a10.out" || fail10 "axis 10: the toolchain pin behind a BOM is not read: $(grep package.cyrius "$W/a10.out")"
cli "$W/a10" build > "$W/a10.out" 2>&1
got=$( [ -x "$W/a10/build/bom" ] && "$W/a10/build/bom" 2>/dev/null )
[ "$got" = "7.8.9" ] || fail10 "axis 10: [package] version behind a BOM did not reach the program (got '$got'): $(tail -2 "$W/a10.out" | tr '\n' ' ')"
# a transitive dep manifest: BOM + `[deps.bar]` on its first line
mkdir -p "$W/a10t/src" "$W/a10foo/dist" "$W/a10bar/dist"
printf 'fn foo_v(): i64 { return 1; }\n' > "$W/a10foo/dist/foo.cyr"
printf 'fn bar_v(): i64 { return 2; }\n' > "$W/a10bar/dist/bar.cyr"
# 6.7.6: a RELATIVE path — a dependency's manifest naming an absolute one is refused (not
# portable); this axis is about the BOM, and a path-only dep's own path-only entry still resolves.
printf '\357\273\277[deps.bar]\npath = "../a10bar"\nmodules = ["dist/bar.cyr"]\n' > "$W/a10foo/cyrius.cyml"
printf '[package]\nname = "t"\n\n[deps.foo]\npath = "%s"\nmodules = ["dist/foo.cyr"]\n' "$W/a10foo" > "$W/a10t/cyrius.cyml"
( cd "$W/a10t" && HOME="$W/home" CYRIUS_HOME="$W/home" CYRIUS_RESOLVED=1 "$W/cyrius" deps ) > "$W/a10.out" 2>&1 || true
[ -f "$W/a10t/lib/foo.cyr" ] || fail10 "axis 10 transitive: the direct dep was not vendored (the fixture is broken): $(tail -2 "$W/a10.out" | tr '\n' ' ')"
cmp -s "$W/a10bar/dist/bar.cyr" "$W/a10t/lib/bar.cyr" || fail10 "axis 10 transitive: a [deps.bar] behind a BOM in a dep's manifest was not resolved: $(tail -2 "$W/a10.out" | tr '\n' ' ')"
[ "$A10" = 0 ] && echo "  ok axis 10: a leading UTF-8 BOM is stepped over: [package] name / version / pin are read, and a transitive [deps.X] on a BOM'd first line resolves"

# ── axis 11: cyriusly reads, and rewrites, the [package] cyrius the CLI reads ───────────
# (6.7.21) `cyriusly use` reported, and `cyriusly use <v>` rewrote, the pin with their own byte
# scanners: `[package]` matched inside an earlier string and in the CYML body, a multi-line array
# line starting `[` ended the table, a `cyrius =` line inside a `"""` string was the pin, and a
# quoted key, a second [package] table, an escaped pin and the legacy cyrius.toml were not read.
# Each row: `use` names the pin the CLI RUNS (a marker store: versions/<v>/bin/cyrius prints
# PINNED-<v>), and after `use 4.5.6` the file is EXACTLY the expected one and the CLI runs 4.5.6.
# CYRIUS_GATE_CYRIUSLY=<built cyriusly> runs it against another binary.
A11=0
fail11() { fail "$@"; A11=1; }
if [ -n "${CYRIUS_GATE_CYRIUSLY:-}" ]; then cp "$CYRIUS_GATE_CYRIUSLY" "$W/cyriusly"
else "$CC" < programs/cyriusly.cyr > "$W/cyriusly" 2> "$W/build.err" || { echo "FAIL: manifest_one_reader: programs/cyriusly.cyr does not build"; tail -3 "$W/build.err"; exit 1; }; fi
chmod +x "$W/cyriusly"
H11="$W/h11"
for v in 1.2.3 4.5.6 9.9.9 6.0.0; do
    mkdir -p "$H11/versions/$v/bin"; printf '#!/bin/sh\necho PINNED-%s\n' "$v" > "$H11/versions/$v/bin/cyrius"; chmod +x "$H11/versions/$v/bin/cyrius"
done
printf '6.0.0\n' > "$H11/current"
cy11() { ( cd "$W/a11" && CYRIUS_HOME="$H11" "$W/cyriusly" "$@" ) > "$W/a11.out" 2> "$W/a11.err"; }
cli11() { ( cd "$W/a11" && unset CYRIUS_RESOLVED && CYRIUS_HOME="$H11" "$W/cyrius" --version ) 2>&1 | head -1; }
# row <label> <file> <manifest> <pin or - for none or ! for refused> <expected after `use 4.5.6`, or - when it must refuse>
row11() {
    rm -rf "$W/a11"; mkdir -p "$W/a11"; printf "$3" > "$W/a11/$2"; cp "$W/a11/$2" "$W/a11.orig"
    r=0; cy11 use || r=$?
    case "$4" in
        -) { [ "$r" = 0 ] && grep -qxF "cyrius 6.0.0 (~/.cyrius/current — global default)" "$W/a11.out"; } \
               || fail11 "axis 11 $1: use (rc $r): $(head -1 "$W/a11.out") $(head -1 "$W/a11.err")"
           [ "$(cli11)" = "cyrius $V" ] || fail11 "axis 11 $1 premise: the CLI runs a pin: $(cli11)" ;;
        !) { [ "$r" = 1 ] && grep -qF "must be a quoted version string" "$W/a11.err" && [ ! -s "$W/a11.out" ]; } \
               || fail11 "axis 11 $1: use (rc $r) did not refuse the pin: $(head -1 "$W/a11.out") $(head -1 "$W/a11.err")"
           case "$(cli11)" in *"must be a quoted version string"*) ;; *) fail11 "axis 11 $1 premise: the CLI does not refuse the pin: $(cli11)" ;; esac ;;
        *) { [ "$r" = 0 ] && grep -qxF "cyrius $4 (pinned in $2)" "$W/a11.out"; } \
               || fail11 "axis 11 $1: use (rc $r) named $(head -1 "$W/a11.out") $(head -1 "$W/a11.err"), the CLI runs $(cli11)"
           [ "$(cli11)" = "PINNED-$4" ] || fail11 "axis 11 $1 premise: the CLI runs $(cli11), not $4" ;;
    esac
    r=0; cy11 use 4.5.6 || r=$?
    if [ "$5" = - ]; then
        { [ "$r" = 1 ] && cmp -s "$W/a11/$2" "$W/a11.orig"; } || fail11 "axis 11 $1: use 4.5.6 (rc $r) did not refuse, or wrote: $(head -1 "$W/a11.out") $(head -1 "$W/a11.err")"
        if [ "$2" = cyrius.toml ] && [ -e "$W/a11/cyrius.cyml" ]; then fail11 "axis 11 $1: use 4.5.6 created a cyrius.cyml"; fi
    else
        printf "$5" > "$W/a11.want"
        { [ "$r" = 0 ] && grep -qxF "Pinned cyrius.cyml to 4.5.6" "$W/a11.out" && cmp -s "$W/a11/$2" "$W/a11.want"; } \
            || fail11 "axis 11 $1: use 4.5.6 (rc $r) wrote $(tr '\n' '|' < "$W/a11/$2"), want $(tr '\n' '|' < "$W/a11.want")"
        [ "$(cli11)" = "PINNED-4.5.6" ] || fail11 "axis 11 $1: after use 4.5.6 the CLI runs $(cli11), not 4.5.6"
    fi
}
row11 "[package] named in an earlier string" cyrius.cyml \
    '[x]\nnote = "see [package]"\ncyrius = "9.9.9"\n\n[package]\nname = "p"\ncyrius = "1.2.3"\n' 1.2.3 \
    '[x]\nnote = "see [package]"\ncyrius = "9.9.9"\n\n[package]\nname = "p"\ncyrius = "4.5.6"\n'
row11 "[package] only in the CYML body" cyrius.cyml '[build]\nentry = "src/main.cyr"\n---\n[package]\ncyrius = "9.9.9"\n' - -
grep -qxF "error: cyrius.cyml has no [package] section" "$W/a11.err" || fail11 "axis 11 [package] only in the CYML body: use 4.5.6 said $(head -1 "$W/a11.err")"
row11 "a multi-line array whose inner line starts [" cyrius.cyml \
    '[package]\nname = "p"\nkw = [\n  ["a"],\n]\ncyrius = "1.2.3"\n' 1.2.3 '[package]\nname = "p"\nkw = [\n  ["a"],\n]\ncyrius = "4.5.6"\n'
row11 "a quoted key" cyrius.cyml '[package]\nname = "p"\n"cyrius" = "1.2.3"\n' 1.2.3 '[package]\nname = "p"\ncyrius = "4.5.6"\n'
row11 "a cyrius = line inside a \"\"\" string" cyrius.cyml \
    '[package]\nname = "p"\ndescription = """\ncyrius = "9.9.9"\n"""\ncyrius = "1.2.3"\n' 1.2.3 \
    '[package]\nname = "p"\ndescription = """\ncyrius = "9.9.9"\n"""\ncyrius = "4.5.6"\n'
row11 "a legacy cyrius.toml" cyrius.toml '[package]\nname = "p"\ncyrius = "1.2.3"\n' 1.2.3 -
grep -qxF "error: no cyrius.cyml in this directory: its manifest is the legacy cyrius.toml" "$W/a11.err" || fail11 "axis 11 a legacy cyrius.toml: use 4.5.6 said $(head -1 "$W/a11.err")"
row11 "an escaped pin (\\\\u002e)" cyrius.cyml '[package]\nname = "p"\ncyrius = "1.2\\u002e3"\n' 1.2.3 '[package]\nname = "p"\ncyrius = "4.5.6"\n'
row11 "a \"\"\" pin" cyrius.cyml '[package]\nname = "p"\ncyrius = """1.2.3"""\n' ! '[package]\nname = "p"\ncyrius = "4.5.6"\n'
row11 "a multi-line array pin (replaced whole)" cyrius.cyml '[package]\ncyrius = [\n  "1.2.3",\n]\nname = "p"\n' ! '[package]\ncyrius = "4.5.6"\nname = "p"\n'
row11 "[package] as the last bytes, no newline" cyrius.cyml '[build]\nentry = "src/main.cyr"\n[package]' - '[build]\nentry = "src/main.cyr"\n[package]\ncyrius = "4.5.6"\n'
row11 "a second [package] table holds the pin" cyrius.cyml '[package]\nname = "p"\n[x]\nk = 1\n[package]\ncyrius = "1.2.3"\n' 1.2.3 \
    '[package]\nname = "p"\n[x]\nk = 1\n[package]\ncyrius = "4.5.6"\n'
row11 "a BOM" cyrius.cyml '\357\273\277[package]\nname = "p"\ncyrius = "1.2.3"\n' 1.2.3 '\357\273\277[package]\nname = "p"\ncyrius = "4.5.6"\n'
row11 "a BOM, no pin (inserted)" cyrius.cyml '\357\273\277[package]\nname = "p"\n' - '\357\273\277[package]\ncyrius = "4.5.6"\nname = "p"\n'
row11 "the pin on the header's last line (a --- body follows)" cyrius.cyml '[package]\nname = "p"\ncyrius = "1.2.3"\n---\nbody\n' 1.2.3 \
    '[package]\nname = "p"\ncyrius = "4.5.6"\n---\nbody\n'
row11 "a blank line between the pin and ---" cyrius.cyml '[package]\nname = "p"\ncyrius = "1.2.3"\n\n---\nbody\n' 1.2.3 \
    '[package]\nname = "p"\ncyrius = "4.5.6"\n\n---\nbody\n'
row11 "[package] on the header's last line, no pin (a --- body follows)" cyrius.cyml '[build]\nentry = "src/main.cyr"\n[package]\n---\nbody\n' - \
    '[build]\nentry = "src/main.cyr"\n[package]\ncyrius = "4.5.6"\n---\nbody\n'
row11 "control: a commented pin line" cyrius.cyml '[package]\nname = "p"\ncyrius = "1.2.3"  # pinned\nversion = "1"\n' 1.2.3 \
    '[package]\nname = "p"\ncyrius = "4.5.6"\nversion = "1"\n'
row11 "control: no pin (inserted at the top of [package])" cyrius.cyml '[package]\nname = "p"\nversion = "1"\n' - '[package]\ncyrius = "4.5.6"\nname = "p"\nversion = "1"\n'
row11 "control: the last line, no newline" cyrius.cyml '[package]\nname = "p"\ncyrius = "1.2.3"' 1.2.3 '[package]\nname = "p"\ncyrius = "4.5.6"\n'
[ "$A11" = 0 ] && echo "  ok axis 11: cyriusly use names the pin the CLI runs, and use 4.5.6 rewrites exactly that key (19 shapes: a [package] in a string or the CYML body, a nested array, a quoted key, a \"\"\" string, the legacy cyrius.toml, an escape, a \"\"\" / array pin, no trailing newline, a second [package], a BOM, the header's last line)"

[ "$FAIL" = 0 ] || exit 1
echo "PASS: manifest_one_reader (whole manifest, TOML values, CYML body, package, 16 MiB refusal, unclosed values, BOM; cyriusly's pin read and rewrite)"
