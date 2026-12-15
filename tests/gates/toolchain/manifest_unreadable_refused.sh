#!/bin/sh
# manifest_unreadable_refused.sh — 6.7.20 (a8): a manifest (cyrius.cyml, or the legacy cyrius.toml)
# that EXISTS and cannot be read is refused BY NAME by every verb that reads one —
# `error: cannot read cyrius.cyml: <why>`, exit 1, nothing written — never read as "no manifest".
# Only a name that does not exist at all (ENOENT, no symlink there) is absent. The same rule holds
# for a dependency's manifest and for a test.cyml.
#
# THE DEFECT (measured on f1864725b): every manifest probe was lib/io.cyr `file_exists`, which
# OPENS the file and answers 0 for any failure, so `chmod 000 cyrius.cyml` was no manifest:
# `cyrius deps` / `distlib` said "no cyrius.cyml or cyrius.toml found", `cyrius build` printed its
# usage, `cyrius test` compiled without the [deps] prepend, `cyrius update` synced the whole
# snapshot (114 files) and locked it, the pin redirect ran this CLI's own toolchain for every verb
# (`--version` exit 0), and beside a cyrius.toml `cyrius update` REPLACED the unreadable cyrius.cyml
# with the toml and deleted the toml. A dependency's unreadable manifest was skipped (its own
# [deps.X] unresolved, exit 0, the lock written), and so was a test.cyml (the unit ran without it).
#
# ROWS
#   A   chmod-000 cyrius.cyml, every verb through the pin redirect (no CYRIUS_RESOLVED): refused,
#       one line, rc 1, nothing written (no lib/, cyrius.lock or build/)
#   R   the same under CYRIUS_RESOLVED=1 — each verb's own manifest read refuses it
#   P   6.7.21 (a2): a manifest that can be READ but not PARSED — a value that never closes — is refused
#       by the pin redirect too. It named the line; a verb that reads no manifest of its own then ran
#       with no pin and exited 0 (`--version` printed this wrapper's own version); a verb that reads the
#       manifest itself exited 1 at its own read. Built from the issue's verbatim manifest:
#   P1  every A verb but `coverage --programs`, and no verb at all: the line exactly once, rc 1, no
#       `^cyrius ` version line, nothing written
#   P2  pinned to an installed 9.9.9 whose `cyrius` prints a marker: refused, the marker never
#       prints (the pin is never executed); the parsable control runs the pin
#   P3  the carve-out, 6.7.10's user decision: `coverage --programs <glob>` / `--programs=<glob>` /
#       `-v coverage --programs=<glob>` run as before (rc 0, the line once, the report the second pass
#       prints); `--programs --exec` is a glob named `--exec` and `--programs=<glob> -- --exec` an
#       operand (the tail is read as `_cli_parse` reads it: past the redirect, named by the verb);
#       a bare `coverage`, `--exec=<glob>` and `--programs <glob> --exec` are refused, rc 1
#   P4  CYRIUS_RESOLVED=1 (the second pass) is unchanged: `--version` rc 0 with its version line,
#       `coverage --programs=<glob>` rc 0 with nothing on stderr
#   P5  every other never-closing shape `_mf_unclosed` names — an inline table, a `"""` and a `'''`
#       string, a quoted key, an `[[array]]` table's value — and an unclosed legacy cyrius.toml:
#       `--version` refused, rc 1 (each pins the marker 9.9.9)
#   B1  a DIRECTORY named cyrius.cyml: "it is a directory (errno 21)"
#   B2  a dangling symlink cyrius.cyml: "it is a symlink whose target does not exist (errno 2)"
#   B3  a symlink loop: "a symlink loop (errno 40)"
#   B4  EACCES on the project directory itself (cwd mode 000): "permission denied (errno 13)"
#   B5  chmod-000 cyrius.toml with no cyrius.cyml: "cannot read cyrius.toml: permission denied"
#   B6  chmod-000 cyrius.cyml beside a readable cyrius.toml: refused naming cyrius.cyml, and
#       `cyrius update` leaves BOTH files as they were (it migrated the toml over the cyml)
#   B7  a dangling cyrius.cyml symlink beside a cyrius.toml: refused, not read as the toml; update
#       leaves both
#   C1  a path dependency's chmod-000 cyrius.cyml: `cyrius deps` names it, rc 1, no cyrius.lock
#   C2  `cyrius deps --dry-run`: named, rc 1
#   C3  local mode (CYRIUS_LOCAL=1): the prescan names it, rc 1, nothing written
#   D1  a chmod-000 tests/u/test.cyml: `cyrius test` fails the unit under it by name (not
#       compiled), the unit outside it passes, rc 1
#   D2  `cyrius build` with it: WARNED by name, builds, rc 0 (a build does not fail on tests/)
#   E   controls (unchanged): no manifest — deps "no cyrius.cyml or cyrius.toml found" rc 1, build
#       prints its usage rc 1, --version rc 0, test runs rc 0; a readable manifest builds and
#       resolves; a legacy cyrius.toml builds; a dependency with no manifest resolves
#   Y   cyriusly (programs/cyriusly.cyr) reads the same file: `use` (Y1 mode 000, Y3 a directory)
#       and `use <v>` (Y2 mode 000, Y4 a dangling symlink) refuse it in the CLI's words, rc 1 — it
#       reported the global default, rc 0, and "no cyrius.cyml in this directory"; Y0 / Y5 / Y6 the
#       readable pin, the absent manifest's global default and its `use <v>` refusal, unchanged;
#       Y7 a symlink loop ("a symlink loop (errno 40)", the CLI's B3 words — it said "the read
#       failed"); Y8 / Y8b a manifest past 16 MiB, the CLI's cap: `use` and `use <v>` refuse it in
#       the CLI's words, nothing written (`use` read it whole and reported its pin, rc 0), and Y8c
#       the CLI's own refusal of that file is the same sentence
#       6.7.21 (a24) — a manifest the CLI READS and cannot PARSE (a value that never closes) is
#       refused by cyriusly too: `use` and `use 1.2.3` print the CLI's own line once, rc 1, nothing
#       on stdout, the manifest byte-identical, and the CLI refuses the file with that line (`use`
#       reported the pin, rc 0; `use 1.2.3` rewrote it, "Pinned", rc 0). Y9 the suiteb review's
#       verbatim array, Y10 an inline table, Y11 a `"""` and Y12 a `'''` string, Y13 a quoted key,
#       Y14 an `[[array]]` table's value (line 8), Y15 the verbatim manifest behind a UTF-8 BOM, Y16 a
#       legacy cyrius.toml with no cyrius.cyml. Y17 / Y17b controls: a multi-line array that closes,
#       and a never-closing value in the CYML body after `---`, are read (the pin reported, `use
#       1.2.3` pins it). Y18 a mode-000 legacy cyrius.toml with no cyrius.cyml (the manifest `cyrius`
#       reads there): refused by name in `use` and `use 1.2.3` (the global default, rc 0). Y19 /
#       Y19b a table name and a quoted key carrying ESC / BEL: the line shows them as \xNN in
#       cyriusly and the CLI alike (cbt/manifest.cyr `_mf_add_shown`) — both printed them raw,
#       clearing the screen / setting the terminal title; a gate failure line prints them as `?`
# As root, chmod 000 does not deny: the A, R, B4-B6, C, D, Y1, Y2 and Y18 rows SKIP by name and the
# gate exits 77 (the P rows need no mode 000 and run).
#
# Hermetic: a mktemp CYRIUS_HOME with the CLI built FROM SOURCE as the pin's own wrapper; path
# deps only. CYRIUS_GATE_CLI=<built cyrius> runs it against another CLI; else a non-Linux host
# SKIPs by name.
#
# Mutation ledger (MEASURED via CYRIUS_GATE_CLI, each mutant built from cbt/ in a scratch copy; the
# unmutated copy PASSED, 73/73, before the P axis):
#   the f1864725b CLI                                  -> 53 red: all A (21) and R (16), B1-B7, C1-C3, D1, D2
#   _mf_absent answers 1 for every failed read         -> the same 53
#   _mf_absent takes a dangling symlink for absent     -> B2 B7 (4 rows)
#   _mf_load returns -1 instead of exiting             -> 11 A, all 16 R, B6, B7 (`update` / `lib sync` sync
#                                                         the whole snapshot after naming it; --version / help exit 0)
#   the local prescan skips an unreadable manifest     -> C3 (lib/ and cyrius.lock written, named twice)
#   the 6768e044e cyriusly (CYRIUS_GATE_CYRIUSLY)      -> Y1 Y2 Y3 Y4 Y7 Y8 Y8b (global default rc 0 / "no cyrius.cyml")
#   the 451a0a91c cyriusly (CYRIUS_GATE_CYRIUSLY; the  -> Y7 ("the read failed (errno 40)"), Y8 (its pin, rc 0),
#   6.7.20 w3lib review)                                  Y8b ("Pinned cyrius.cyml to 1.2.3", rc 0)
# The Y9 - Y19b rows (6.7.21, a24; measured 2026-12-14, the fixed cyriusly 144/144, with Y19 153/153):
#   the 9730e0c2b cyriusly (6.7.21 before a24)         -> 18 red: Y9 - Y15 `use` (the pin, rc 0) and `use 1.2.3`
#                                                         ("Pinned", rc 0); Y16 and Y18 `use` (the global
#                                                         default, rc 0) and `use 1.2.3` ("no cyrius.cyml")
#   no `---` header cut                                -> Y17b (both rows: the body's value refused)
#   no legacy cyrius.toml fallback                     -> Y16, Y18 (4 rows)
#   the UTF-8 BOM not stepped over                     -> none: EQUIVALENT for this check (the BOM bytes
#                                                         read as a non-key line; the line count is the same)
#   the 9730e0c2b CLI (CYRIUS_GATE_CLI; names unescaped) -> Y19, Y19b and its no-raw-byte row (3)
#   the 3f7d9bbcc cyriusly (names unescaped)           -> Y19, Y19b `use` / `use 1.2.3` and their no-raw-byte rows (6)
# The P axis (6.7.21, a2; measured 2026-12-14, the unmutated CLI 113/113):
#   the 6d086abd9 CLI (6.7.20)                         -> 13 red: P1 --version, help, no verb (rc 0; --version
#                                                         printed 6.7.20), P1 fmt and lint (rc 0, the stub
#                                                         tool ran); P2 --version; P3 bare coverage (the line
#                                                         twice); all 6 P5. The other P1 verbs already exited 1
#                                                         at their own manifest read. (Before the stub tools
#                                                         (6.7.21 integration) fmt / lint died at "tool not
#                                                         found", rc 1, and read as refused: 11 red.)
#   no carve-out (`_redir_cov_text` answers 0)          -> P3's 5 pass-through rows (rc 1, no report)
#   a bare value flag does not take the next token     -> P3 `--programs --exec` (read as the exec mode)
#   `--` does not end the flags                        -> P3 `--programs=<glob> -- --exec`
#   the refusal above the CYRIUS_RESOLVED return       -> P4 --version (the second pass refused)
#   the `--exec` test dropped from the carve-out       -> none: EQUIVALENT — `--programs <glob> --exec` then
#                                                         reaches the verb, whose exec-mode read refuses with the
#                                                         same bytes (the line once, rc 1, nothing resolved;
#                                                         coverage_exec_cli.sh X3b)
set -eu
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT"
CC=${CYCC:-"$ROOT/build/cycc"}
OS=$(uname -s 2>/dev/null || echo unknown)
G=manifest_unreadable_refused
W=$(mktemp -d) && [ -d "$W" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'chmod -R u+rwx "$W" 2>/dev/null || true; rm -rf "$W"' EXIT
pass=0; fail=0; GATE_SKIPS=0; VIA=redirect
ok()  { echo "  ok: $1"; pass=$((pass+1)); }
bad() { echo "  FAIL: $1"; fail=$((fail+1)); }
V=$(tr -d '[:space:]' < "$ROOT/VERSION")

nohost() {
    if [ "$OS" = Linux ]; then echo "FAIL: $G: $1"; exit 1; fi
    echo "SKIP: $G: $1 (pass CYRIUS_GATE_CLI=<built cyrius> to run here)"; exit 77
}
[ -x "$CC" ] || nohost "build/cycc missing"
if [ -n "${CYRIUS_GATE_CLI:-}" ]; then
    [ -x "$CYRIUS_GATE_CLI" ] || { echo "FAIL: $G: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is not executable"; exit 1; }
    # an EMPTY file "executes" (as an empty shell script, exit 0): named, not read as a CLI doing nothing
    [ -s "$CYRIUS_GATE_CLI" ] || { echo "FAIL: $G: CYRIUS_GATE_CLI=$CYRIUS_GATE_CLI is EMPTY"; exit 1; }
    cp "$CYRIUS_GATE_CLI" "$W/cyrius"
else
    ( cd "$ROOT" && cat cbt/cyrius.cyr | "$CC" > "$W/cyrius" 2>/dev/null ) || nohost "could not build cbt/cyrius.cyr"
    [ -s "$W/cyrius" ] || nohost "cbt/cyrius.cyr built an EMPTY binary"
fi
chmod +x "$W/cyrius"
"$W/cyrius" --version >/dev/null 2>&1 || nohost "the CLI under test does not execute here"
H="$W/home"; mkdir -p "$H/versions/$V/bin" "$H/versions/$V/lib" "$H/deps"
cp -r "$ROOT/lib/." "$H/versions/$V/lib/"
cp "$W/cyrius" "$H/versions/$V/bin/cyrius"; cp "$CC" "$H/versions/$V/bin/cycc"
chmod +x "$H/versions/$V/bin/cyrius" "$H/versions/$V/bin/cycc"
# Stub cyrfmt / cyrlint that print a marker and exit 0: without them `fmt` / `lint` died at a missing
# tool ("tool not found", rc 1), which refused() read as refused — so the P1 fmt / lint rows passed on
# a CLI whose redirect ran the verb (6.7.20: rc 0, the tool ran). refused() fails on the marker and on
# "tool not found", so no verb passes by dying at a missing tool. CHANGELOG [6.7.21]
for _t in cyrfmt cyrlint; do
    printf '#!/bin/sh\necho "TOOL-RAN %s $*"\nexit 0\n' "$_t" > "$H/versions/$V/bin/$_t"
    chmod +x "$H/versions/$V/bin/$_t"
done
printf '%s\n' "$V" > "$H/current"; ln -s "$H/versions/$V/bin" "$H/bin"; ln -s "$H/versions/$V/lib" "$H/lib"
CY="$H/versions/$V/bin/cyrius"
export CYRIUS_HOME="$H"
unset CYRIUS_RESOLVED CYRIUS_LOCAL 2>/dev/null || true
ROOTUSER=0; [ "$(id -u)" = 0 ] && ROOTUSER=1

mkp() {   # $1 = project dir: a pin, [build], [deps] stdlib, a program and a test
    rm -rf "$1"; mkdir -p "$1/src" "$1/tests"
    printf '[package]\nname = "p"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[build]\nentry = "src/main.cyr"\noutput = "build/p"\n\n[deps]\nstdlib = ["string"]\n' "$V" > "$1/cyrius.cyml"
    printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$1/src/main.cyr"
    printf 'var r = 0;\nsyscall(60, r);\n' > "$1/tests/a.tcyr"
}
run() {   # $1 = dir, $2.. = argv; sets rc, writes $W/o and $W/e
    d=$1; shift; VIA=redirect
    rc=0; if ( cd "$d" && "$CY" "$@" > "$W/o" 2> "$W/e" ); then rc=0; else rc=$?; fi
}
runr() {  # run with CYRIUS_RESOLVED=1 (the second pass: no pin redirect)
    d=$1; shift; VIA=resolved
    rc=0; if ( cd "$d" && CYRIUS_RESOLVED=1 "$CY" "$@" > "$W/o" 2> "$W/e" ); then rc=0; else rc=$?; fi
}
lines() { grep -cF "$1" "$W/e" "$W/o" | awk -F: '{ s += $NF } END { print s + 0 }'; }
# refused <label> <dir> <expected error line>: rc 1, the line exactly once, no "no manifest" fallback,
# nothing written into the project; through the pin redirect, no version line either (the verb never
# ran — P1: `--version` printed this wrapper's own). The second pass (`runr`) keeps its order:
# `--version` prints its line, then its manifest read refuses (R).
refused() {
    _vl=0; [ "$VIA" = redirect ] && grep -q "^cyrius " "$W/o" && _vl=1
    if [ "$rc" -eq 1 ] && [ "$(lines "$3")" = 1 ] && ! grep -qF "no cyrius.cyml or cyrius.toml" "$W/e" \
       && ! grep -q "^Usage:" "$W/o" && [ "$_vl" = 0 ] \
       && ! grep -qE "TOOL-RAN|tool not found" "$W/e" "$W/o" \
       && [ ! -e "$2/lib" ] && [ ! -e "$2/cyrius.lock" ] && [ ! -e "$2/build" ]; then
        ok "$1"
    else
        bad "$1 (rc=$rc; wrote: $(cd "$2" && ls -d lib cyrius.lock build 2>/dev/null | tr '\n' ' ')): $(head -2 "$W/e" | tr '\n' '|') $(head -1 "$W/o")"
    fi
}
PERM="error: cannot read cyrius.cyml: permission denied (errno 13)"
# The A list: every verb through the pin redirect, one per word ('+' for a space). P1 walks it too.
AVERBS="deps deps+--dry-run distlib build build+src/main.cyr+build/x run+src/main.cyr test bench fuzz
        check+src/main.cyr update lib+sync publish package audit capacity coverage+--programs+src/main.cyr
        --version help fmt+src/main.cyr lint+src/main.cyr"

# ── A / R: a chmod-000 cyrius.cyml, every verb ─────────────────────────────────────────────
if [ "$ROOTUSER" = 1 ]; then
    echo "  SKIP: A, R — running as root (uid 0 reads a mode-000 file)"; GATE_SKIPS=$((GATE_SKIPS + 1))
else
    P="$W/a"; mkp "$P"; chmod 000 "$P/cyrius.cyml"
    for v in $AVERBS; do
        v=$(printf '%s' "$v" | tr '+' ' ')
        # shellcheck disable=SC2086
        run "$P" $v; refused "A cyrius $v (pin redirect): refused by name" "$P" "$PERM"
    done
    for v in "deps" "deps --dry-run" "distlib" "build" "build src/main.cyr build/x" "run src/main.cyr" "test" "bench" \
             "fuzz" "update" "lib sync" "publish" "package" "audit" "coverage --programs src/main.cyr" "--version"; do
        # shellcheck disable=SC2086
        runr "$P" $v; refused "R CYRIUS_RESOLVED=1 cyrius $v: refused by name" "$P" "$PERM"
    done
    chmod 644 "$P/cyrius.cyml"
fi

# ── P: a manifest that reads and cannot be PARSED — a value that never closes (6.7.21, a2) ───
# The issue's verbatim manifest (issues/archived/2026-12-13-pin-redirect-runs-on-a-manifest-with-an-unclosed-value.md).
VERBATIM='[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "6.7.20"\n\n[x]\nk = ["a"\n'
TAIL=" opens a value that never closes (an array, inline table or \"\"\"/''' string with no end): every line after it would be read as part of it; close it"
UNCL="error: cyrius.cyml:7: [x] k$TAIL"
P="$W/p"; mkp "$P"; printf "$VERBATIM" > "$P/cyrius.cyml"
for v in $AVERBS; do
    v=$(printf '%s' "$v" | tr '+' ' ')
    [ "$v" = "coverage --programs src/main.cyr" ] && continue   # the carve-out: P3
    # shellcheck disable=SC2086
    run "$P" $v; refused "P1 cyrius $v beside a never-closing value (pin redirect): refused" "$P" "$UNCL"
done
run "$P"; refused "P1 cyrius with no verb beside it: refused" "$P" "$UNCL"
# P2: the pin is never executed. A fake installed 9.9.9 whose `cyrius` prints a marker.
mkdir -p "$H/versions/9.9.9/bin"
printf '#!/bin/sh\necho PINNED-9.9.9-RAN\n' > "$H/versions/9.9.9/bin/cyrius"; chmod +x "$H/versions/9.9.9/bin/cyrius"
P="$W/p2"; mkp "$P"
printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "9.9.9"\n\n[x]\nk = ["a"\n' > "$P/cyrius.cyml"
for v in --version build; do
    run "$P" "$v"; refused "P2 cyrius $v pinned to an installed 9.9.9, beside a never-closing value: refused" "$P" "$UNCL"
    grep -q PINNED-9.9.9-RAN "$W/o" && bad "P2 cyrius $v ... executed the 9.9.9 pin"
done
printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "9.9.9"\n' > "$P/cyrius.cyml"
run "$P" --version
if [ "$rc" -eq 0 ] && grep -qx PINNED-9.9.9-RAN "$W/o"; then ok "P2 control: the parsable manifest's 9.9.9 pin runs"
else bad "P2 control (rc=$rc): $(head -2 "$W/e" | tr '\n' '|') $(head -1 "$W/o")"; fi
# P3: the carve-out. A public fn under src/ for the text report to measure; the second pass
# (CYRIUS_RESOLVED=1) is what the carve-out ran before, so its stdout is the reference.
P="$W/p3"; mkp "$P"; printf "$VERBATIM" > "$P/cyrius.cyml"
printf 'fn pone(): i64 { return 1; }\n' > "$P/src/lib.cyr"
printf 'include "src/lib.cyr"\nvar r = pone() - 1;\nsyscall(60, r);\n' > "$P/tests/a.tcyr"
runr "$P" coverage --programs=src/main.cyr; cp "$W/o" "$W/p3ref0"
if [ "$rc" -eq 0 ] && grep -qx "=== Coverage Report ===" "$W/p3ref0" && grep -q "lib.cyr  *1/1 fns" "$W/p3ref0"; then :
else bad "P3 premise: the second pass's text report (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
for v in "coverage --programs src/main.cyr" "coverage --programs=src/main.cyr" "-v coverage --programs=src/main.cyr"; do
    # shellcheck disable=SC2086
    runr "$P" $v; cp "$W/o" "$W/p3ref"
    # shellcheck disable=SC2086
    run "$P" $v
    if [ "$rc" -eq 0 ] && cmp -s "$W/o" "$W/p3ref" && [ "$(wc -l < "$W/e")" = 1 ] && [ "$(lines "$UNCL")" = 1 ] \
       && [ ! -e "$P/lib" ] && [ ! -e "$P/cyrius.lock" ] && [ ! -e "$P/build" ]; then
        ok "P3 cyrius $v: the carve-out runs as before (rc 0, the line once, the text report)"
    else bad "P3 cyrius $v (rc=$rc): $(head -2 "$W/e" | tr '\n' '|') $(head -1 "$W/o")"; fi
done
run "$P" coverage --programs --exec
if [ "$rc" -eq 1 ] && [ "$(lines "$UNCL")" = 1 ] && grep -qxF "error: coverage: no such program (--programs / [coverage] programs): --exec" "$W/e"; then
    ok "P3 cyrius coverage --programs --exec: a glob named --exec, read as the parser reads it (past the redirect, named by the verb)"
else bad "P3 cyrius coverage --programs --exec (rc=$rc): $(head -3 "$W/e" | tr '\n' '|')"; fi
run "$P" coverage --programs=src/main.cyr -- --exec
if [ "$rc" -eq 1 ] && [ "$(lines "$UNCL")" = 1 ] && grep -qxF "error: not a directory: --exec" "$W/e"; then
    ok "P3 cyrius coverage --programs=<glob> -- --exec: an operand after \`--\` (past the redirect, named by the verb)"
else bad "P3 cyrius coverage --programs=<glob> -- --exec (rc=$rc): $(head -3 "$W/e" | tr '\n' '|')"; fi
for v in "coverage" "coverage --exec=src/main.cyr" "coverage --programs src/main.cyr --exec"; do
    # shellcheck disable=SC2086
    run "$P" $v; refused "P3 cyrius $v (not the carve-out): refused" "$P" "$UNCL"
done
# P4: the second pass is unchanged.
P="$W/p"
runr "$P" --version
if [ "$rc" -eq 0 ] && grep -qx "cyrius $V" "$W/o"; then ok "P4 CYRIUS_RESOLVED=1 cyrius --version: unchanged (rc 0, its version line)"
else bad "P4 CYRIUS_RESOLVED=1 --version (rc=$rc): $(head -2 "$W/e" | tr '\n' '|') $(head -1 "$W/o")"; fi
P="$W/p3"
runr "$P" coverage --programs=src/main.cyr
if [ "$rc" -eq 0 ] && cmp -s "$W/o" "$W/p3ref0" && [ ! -s "$W/e" ]; then ok "P4 CYRIUS_RESOLVED=1 cyrius coverage --programs=: unchanged (rc 0, nothing on stderr)"
else bad "P4 CYRIUS_RESOLVED=1 coverage --programs= (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
# P5: the other never-closing shapes, each pinned to the marker 9.9.9 (a run that got past the
# redirect would print it).
P="$W/p5"; mkp "$P"
PH='[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "9.9.9"\n\n[x]\n'
for s in 'k = {a = 1\n|[x] k|an inline table' 'k = """abc\n|[x] k|a """ string' "k = '''abc\\n|[x] k|a ''' string" \
         '"""k = 1\n|a quoted key opens a string that never closes|a quoted key' '[[t]]\nk = ["a"\n|[[t]] k|an [[array]] table'; do
    body=${s%%|*}; rest=${s#*|}; what=${rest%%|*}; label=${rest#*|}
    printf "$PH$body" > "$P/cyrius.cyml"
    ln=7; [ "$label" = "an [[array]] table" ] && ln=8
    if [ "$label" = "a quoted key" ]; then want="error: cyrius.cyml:$ln: $what (an array, inline table or \"\"\"/''' string with no end): every line after it would be read as part of it; close it"
    else want="error: cyrius.cyml:$ln: $what$TAIL"; fi
    run "$P" --version; refused "P5 $label that never closes: --version refused" "$P" "$want"
done
rm -f "$P/cyrius.cyml"; printf "$VERBATIM" > "$P/cyrius.toml"
run "$P" --version; refused "P5 a legacy cyrius.toml (no cyrius.cyml) with a never-closing value: --version refused" "$P" "error: cyrius.toml:7: [x] k$TAIL"

# ── B: the other shapes of "exists" ────────────────────────────────────────────────────────
P="$W/b1"; mkp "$P"; rm "$P/cyrius.cyml"; mkdir "$P/cyrius.cyml"
run "$P" deps; refused "B1 a directory named cyrius.cyml: deps" "$P" "error: cannot read cyrius.cyml: it is a directory (errno 21)"
runr "$P" build; refused "B1 ... build (CYRIUS_RESOLVED=1)" "$P" "error: cannot read cyrius.cyml: it is a directory (errno 21)"
P="$W/b2"; mkp "$P"; rm "$P/cyrius.cyml"; ln -s missing.cyml "$P/cyrius.cyml"
run "$P" deps; refused "B2 a dangling symlink cyrius.cyml: deps" "$P" "error: cannot read cyrius.cyml: it is a symlink whose target does not exist (errno 2)"
runr "$P" test; refused "B2 ... test (CYRIUS_RESOLVED=1)" "$P" "error: cannot read cyrius.cyml: it is a symlink whose target does not exist (errno 2)"
P="$W/b3"; mkp "$P"; rm "$P/cyrius.cyml"; ln -s cyrius.cyml "$P/cyrius.cyml"
run "$P" build; refused "B3 a symlink loop: build" "$P" "error: cannot read cyrius.cyml: a symlink loop (errno 40)"
if [ "$ROOTUSER" = 1 ]; then
    echo "  SKIP: B4, B5, B6 — running as root (uid 0 reads a mode-000 file and directory)"; GATE_SKIPS=$((GATE_SKIPS + 1))
else
    P="$W/b4"; mkp "$P"
    rc=0; if ( cd "$P" && chmod 000 "$P" && "$CY" deps > "$W/o" 2> "$W/e" ); then rc=0; else rc=$?; fi
    chmod 755 "$P"
    refused "B4 EACCES on the project directory (cwd mode 000): deps" "$P" "$PERM"
    P="$W/b5"; mkp "$P"; mv "$P/cyrius.cyml" "$P/cyrius.toml"; chmod 000 "$P/cyrius.toml"
    run "$P" build; refused "B5 a chmod-000 cyrius.toml (no cyrius.cyml): build" "$P" "error: cannot read cyrius.toml: permission denied (errno 13)"
    chmod 644 "$P/cyrius.toml"
    P="$W/b6"; mkp "$P"; cp "$P/cyrius.cyml" "$P/cyrius.toml"; printf '# the cyml\n' >> "$P/cyrius.cyml"; chmod 000 "$P/cyrius.cyml"
    b6c=$(cksum < "$P/cyrius.toml")
    runr "$P" update; refused "B6 a chmod-000 cyrius.cyml beside a cyrius.toml: update (CYRIUS_RESOLVED=1)" "$P" "$PERM"
    chmod 644 "$P/cyrius.cyml"
    if [ -f "$P/cyrius.toml" ] && [ "$(cksum < "$P/cyrius.toml")" = "$b6c" ] && [ "$(tail -1 "$P/cyrius.cyml")" = "# the cyml" ]; then
        ok "B6 ... both files left as they were (the toml was not migrated over the cyml)"
    else bad "B6 update rewrote the project's manifests: $(ls "$P" | tr '\n' ' ') / cyml ends '$(tail -1 "$P/cyrius.cyml")'"; fi
fi
P="$W/b7"; mkp "$P"; mv "$P/cyrius.cyml" "$P/cyrius.toml"; ln -s gone.cyml "$P/cyrius.cyml"
b7c=$(cksum < "$P/cyrius.toml")
runr "$P" update; refused "B7 a dangling cyrius.cyml beside a cyrius.toml: update (CYRIUS_RESOLVED=1)" "$P" "error: cannot read cyrius.cyml: it is a symlink whose target does not exist (errno 2)"
if [ -f "$P/cyrius.toml" ] && [ "$(cksum < "$P/cyrius.toml")" = "$b7c" ] && [ -L "$P/cyrius.cyml" ] && [ ! -e "$P/gone.cyml" ]; then
    ok "B7 ... both left as they were"
else bad "B7 update touched the manifests: $(ls -l "$P" | tr '\n' ' ')"; fi

# ── C: a dependency's manifest ─────────────────────────────────────────────────────────────
mkdep() {   # $1 project, $2 path dependency (its own manifest declares a local [deps.inner])
    rm -rf "$1" "$2"; mkdir -p "$2/dist" "$2/inner/dist" "$1/src"
    printf 'fn pd_v(): i64 { return 2; }\n' > "$2/dist/pd.cyr"
    printf 'fn inner_v(): i64 { return 3; }\n' > "$2/inner/dist/inner.cyr"
    printf '[package]\nname = "pd"\nversion = "0.0.1"\n\n[deps.inner]\npath = "inner"\nmodules = ["dist/inner.cyr"]\n' > "$2/cyrius.cyml"
    printf '[package]\nname = "p"\nversion = "0.0.1"\nlanguage = "cyrius"\ncyrius = "%s"\n\n[deps.pd]\npath = "%s"\nmodules = ["dist/pd.cyr"]\n' "$V" "$2" > "$1/cyrius.cyml"
    printf 'fn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n' > "$1/src/main.cyr"
}
P="$W/c"; PD="$W/cdep"
mkdep "$P" "$PD"
run "$P" deps
if [ "$rc" -eq 0 ] && [ -f "$P/lib/inner.cyr" ] && [ -f "$P/cyrius.lock" ]; then ok "C0 control: a readable dependency manifest resolves its own [deps.inner]"
else bad "C0 control (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
if [ "$ROOTUSER" = 1 ]; then
    echo "  SKIP: C1-C3 — running as root (uid 0 reads a mode-000 file)"; GATE_SKIPS=$((GATE_SKIPS + 1))
else
    DERR="error: cannot read $PD/cyrius.cyml: permission denied (errno 13)"
    mkdep "$P" "$PD"; chmod 000 "$PD/cyrius.cyml"
    run "$P" deps
    if [ "$rc" -eq 1 ] && [ "$(lines "$DERR")" = 1 ] && [ ! -e "$P/cyrius.lock" ]; then ok "C1 a dependency's chmod-000 manifest: deps names it, rc 1, no cyrius.lock"
    else bad "C1 (rc=$rc, lock: $(ls "$P/cyrius.lock" 2>/dev/null)): $(head -2 "$W/e" | tr '\n' '|')"; fi
    rm -rf "$P/lib"
    run "$P" deps --dry-run
    if [ "$rc" -eq 1 ] && [ "$(lines "$DERR")" = 1 ] && [ ! -e "$P/lib" ] && [ ! -e "$P/cyrius.lock" ]; then ok "C2 ... deps --dry-run names it, rc 1, nothing written"
    else bad "C2 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
    rc=0; if ( cd "$P" && CYRIUS_LOCAL=1 "$CY" deps > "$W/o" 2> "$W/e" ); then rc=0; else rc=$?; fi
    if [ "$rc" -eq 1 ] && [ "$(lines "$DERR")" = 1 ] && [ ! -e "$P/lib" ] && [ ! -e "$P/build" ] && [ ! -e "$P/cyrius.lock" ]; then
        ok "C3 ... local mode (CYRIUS_LOCAL=1): the prescan names it, rc 1, nothing written"
    else bad "C3 (rc=$rc; wrote: $(cd "$P" && ls -d lib build cyrius.lock 2>/dev/null | tr '\n' ' ')): $(head -2 "$W/e" | tr '\n' '|')"; fi
    chmod 644 "$PD/cyrius.cyml"
fi

# ── D: a test.cyml ─────────────────────────────────────────────────────────────────────────
if [ "$ROOTUSER" = 1 ]; then
    echo "  SKIP: D1, D2 — running as root (uid 0 reads a mode-000 file)"; GATE_SKIPS=$((GATE_SKIPS + 1))
else
    P="$W/d"; mkp "$P"; mkdir -p "$P/tests/u"
    printf '[test]\ndefines = ["UNIT_CFG"]\n' > "$P/tests/u/test.cyml"
    printf 'var r = 7;\n#ifdef UNIT_CFG\nr = 0;\n#endif\nsyscall(60, r);\n' > "$P/tests/u/b.tcyr"
    run "$P" test
    if [ "$rc" -eq 0 ] && grep -q "2 passed, 0 failed" "$W/o"; then ok "D0 control: tests/u/test.cyml's [test] reaches its unit (2 passed)"
    else bad "D0 control (rc=$rc): $(tail -2 "$W/o" | tr '\n' '|') $(head -2 "$W/e" | tr '\n' '|')"; fi
    rm -rf "$P/lib" "$P/cyrius.lock" "$P/build"
    chmod 000 "$P/tests/u/test.cyml"
    run "$P" test
    if [ "$rc" -eq 1 ] && grep -qxF "error: cannot read tests/u/test.cyml: permission denied (errno 13)" "$W/e" \
       && cat "$W/o" "$W/e" | grep -q "FAIL: tests/u/b.tcyr (not compiled" && grep -q "1 passed, 1 failed" "$W/o"; then
        ok "D1 a chmod-000 tests/u/test.cyml: cyrius test fails the unit under it by name (not run without its [test]), rc 1"
    else bad "D1 (rc=$rc): $(tail -2 "$W/o" | tr '\n' '|') $(head -3 "$W/e" | tr '\n' '|')"; fi
    rm -rf "$P/lib" "$P/cyrius.lock" "$P/build"
    run "$P" build
    if [ "$rc" -eq 0 ] && [ -x "$P/build/p" ] && grep -qF "cannot read tests/u/test.cyml: permission denied (errno 13)" "$W/e"; then
        ok "D2 ... cyrius build warns by name and builds, rc 0"
    else bad "D2 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
    chmod 644 "$P/tests/u/test.cyml"
fi

# ── E: controls — what is absent stays absent, what reads still reads ──────────────────────
P="$W/e1"; mkp "$P"; rm "$P/cyrius.cyml"
run "$P" deps
if [ "$rc" -eq 1 ] && grep -qxF "error: no cyrius.cyml or cyrius.toml found" "$W/e" && ! grep -q "cannot read" "$W/e"; then ok "E1 no manifest: deps says none was found, rc 1"
else bad "E1 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
run "$P" build
if [ "$rc" -eq 1 ] && grep -q "^Usage: cyrius build" "$W/o" && ! grep -q "cannot read" "$W/e"; then ok "E2 no manifest: a bare build prints its usage, rc 1"
else bad "E2 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|') $(head -1 "$W/o")"; fi
run "$P" --version
if [ "$rc" -eq 0 ] && grep -qxF "cyrius $V" "$W/o"; then ok "E3 no manifest: --version, rc 0"
else bad "E3 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|') $(head -1 "$W/o")"; fi
run "$P" test
if [ "$rc" -eq 0 ] && grep -q "1 passed, 0 failed" "$W/o"; then ok "E4 no manifest: test runs, rc 0"
else bad "E4 (rc=$rc): $(tail -2 "$W/o" | tr '\n' '|') $(head -2 "$W/e" | tr '\n' '|')"; fi
P="$W/e5"; mkp "$P"
run "$P" build
if [ "$rc" -eq 0 ] && [ -x "$P/build/p" ] && [ -f "$P/cyrius.lock" ]; then ok "E5 a readable manifest: build resolves and builds, rc 0"
else bad "E5 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
P="$W/e6"; mkp "$P"; mv "$P/cyrius.cyml" "$P/cyrius.toml"
run "$P" build
if [ "$rc" -eq 0 ] && [ -x "$P/build/p" ]; then ok "E6 a readable legacy cyrius.toml (no cyrius.cyml): build reads it, rc 0"
else bad "E6 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi
P="$W/e7"; PD="$W/e7dep"; mkdep "$P" "$PD"; rm "$PD/cyrius.cyml"
run "$P" deps
if [ "$rc" -eq 0 ] && [ -f "$P/lib/pd.cyr" ] && [ -f "$P/cyrius.lock" ]; then ok "E7 a dependency with no manifest resolves, rc 0"
else bad "E7 (rc=$rc): $(head -2 "$W/e" | tr '\n' '|')"; fi

# ── Y: cyriusly reads the same cyrius.cyml (programs/cyriusly.cyr) ──────────────────────────
# `cyriusly use` reported "(~/.cyrius/current — global default)", rc 0, for a manifest `cyrius`
# refuses; `use <v>` said "no cyrius.cyml in this directory". CYRIUS_GATE_CYRIUSLY=<built
# cyriusly> runs these rows against another binary.
if [ -n "${CYRIUS_GATE_CYRIUSLY:-}" ]; then
    [ -x "$CYRIUS_GATE_CYRIUSLY" ] && [ -s "$CYRIUS_GATE_CYRIUSLY" ] || { echo "FAIL: $G: CYRIUS_GATE_CYRIUSLY=$CYRIUS_GATE_CYRIUSLY is not an executable binary"; exit 1; }
    cp "$CYRIUS_GATE_CYRIUSLY" "$W/cyriusly"
else
    ( cd "$ROOT" && "$CC" < programs/cyriusly.cyr > "$W/cyriusly" 2>/dev/null ) || nohost "could not build programs/cyriusly.cyr"
    [ -s "$W/cyriusly" ] || nohost "programs/cyriusly.cyr built an EMPTY binary"
fi
chmod +x "$W/cyriusly"
YH="$W/yhome"; mkdir -p "$YH/versions/$V/bin" "$YH/versions/1.2.3/bin"; printf '%s\n' "$V" > "$YH/current"
yrun() {  # $1 = dir, $2.. = cyriusly argv; sets rc, writes $W/o and $W/e
    d=$1; shift
    rc=0; if ( cd "$d" && CYRIUS_HOME="$YH" "$W/cyriusly" "$@" > "$W/o" 2> "$W/e" ); then rc=0; else rc=$?; fi
}
yrefused() {  # <label> <why>
    if [ "$rc" -eq 1 ] && grep -qxF "cyriusly: cannot read cyrius.cyml: $2 — \`cyrius\` refuses this manifest too" "$W/e" \
       && ! grep -q "global default" "$W/o" && ! grep -q "no cyrius.cyml" "$W/e"; then ok "$1"
    else bad "$1 (rc=$rc): $(head -1 "$W/e") $(head -1 "$W/o")"; fi
}
P="$W/y"; rm -rf "$P"; mkdir -p "$P"
printf '[package]\nname = "y"\ncyrius = "1.2.3"\n' > "$P/cyrius.cyml"
yrun "$P" use
if [ "$rc" -eq 0 ] && grep -qxF "cyrius 1.2.3 (pinned in cyrius.cyml)" "$W/o"; then ok "Y0 control: cyriusly use reports the readable pin"
else bad "Y0 control (rc=$rc): $(head -1 "$W/e") $(head -1 "$W/o")"; fi
if [ "$ROOTUSER" = 1 ]; then
    echo "  SKIP: Y1, Y2 — running as root (uid 0 reads a mode-000 file)"; GATE_SKIPS=$((GATE_SKIPS + 1))
else
    chmod 000 "$P/cyrius.cyml"
    yrun "$P" use; yrefused "Y1 a mode-000 cyrius.cyml: cyriusly use refuses it by name (not the global default)" "permission denied (errno 13)"
    yrun "$P" use 1.2.3; yrefused "Y2 ... cyriusly use 1.2.3 refuses it by name (not \"no cyrius.cyml\")" "permission denied (errno 13)"
    chmod 644 "$P/cyrius.cyml"
fi
rm "$P/cyrius.cyml"; mkdir "$P/cyrius.cyml"
yrun "$P" use; yrefused "Y3 a directory named cyrius.cyml: cyriusly use" "it is a directory (errno 21)"
rmdir "$P/cyrius.cyml"; ln -s gone.cyml "$P/cyrius.cyml"
yrun "$P" use 1.2.3; yrefused "Y4 a dangling cyrius.cyml symlink: cyriusly use 1.2.3 (nothing written through it)" "it is a symlink whose target does not exist (errno 2)"
[ -e "$P/gone.cyml" ] && bad "Y4 ... wrote gone.cyml through the link"
rm -f "$P/cyrius.cyml"
yrun "$P" use
if [ "$rc" -eq 0 ] && grep -qF "(~/.cyrius/current — global default)" "$W/o"; then ok "Y5 control: no cyrius.cyml — cyriusly use reports the global default, rc 0"
else bad "Y5 control (rc=$rc): $(head -1 "$W/e") $(head -1 "$W/o")"; fi
yrun "$P" use 1.2.3
if [ "$rc" -eq 1 ] && grep -qxF "error: no cyrius.cyml in this directory." "$W/e"; then ok "Y6 control: no cyrius.cyml — cyriusly use 1.2.3 says so, rc 1"
else bad "Y6 control (rc=$rc): $(head -1 "$W/e")"; fi
# Y7 / Y8: the two shapes cyriusly named in other words than the CLI's (the 6.7.20 w3lib review).
ln -s cyrius.cyml "$P/cyrius.cyml"
yrun "$P" use; yrefused "Y7 a symlink loop: cyriusly use names it as the CLI does (B3)" "a symlink loop (errno 40)"
rm -f "$P/cyrius.cyml"
{ printf '[package]\nname = "y"\ncyrius = "1.2.3"\n'; head -c 17000000 /dev/zero | tr '\0' '#'; printf '\n'; } > "$P/cyrius.cyml"
CAP="it is larger than 16 MiB, the manifest cap"
ysum=$(cksum < "$P/cyrius.cyml")
yrun "$P" use; yrefused "Y8 a 17,000,039-byte cyrius.cyml (past the 16 MiB cap): cyriusly use refuses it (not its pin, rc 0)" "$CAP"
yrun "$P" use 1.2.3; yrefused "Y8b ... cyriusly use 1.2.3 refuses it" "$CAP"
[ "$(cksum < "$P/cyrius.cyml")" = "$ysum" ] || bad "Y8b ... cyriusly use 1.2.3 rewrote the manifest"
run "$P" --version; refused "Y8c ... and the CLI refuses that file in the same words" "$P" "error: cannot read cyrius.cyml: $CAP"
rm -f "$P/cyrius.cyml"
# Y9 - Y16 (6.7.21's a24): a manifest `cyrius` reads and cannot PARSE — a value that never closes —
# is refused by `cyriusly use` and `use <v>` in the CLI's words: that one line, rc 1, nothing on
# stdout, the manifest byte-identical; the CLI refuses the same file with the same line. Through
# 6.7.20 `use` reported the pin, rc 0, and `use 1.2.3` rewrote it ("Pinned", rc 0) in a manifest
# that stayed unparsable. Y9 is the suiteb review's verbatim manifest.
yuncl() {  # <label> <file> <the CLI's line>
    _ys=$(cksum < "$P/$2")
    for _yv in "use" "use 1.2.3"; do
        # shellcheck disable=SC2086
        yrun "$P" $_yv
        if [ "$rc" -eq 1 ] && [ "$(grep -cxF "$3" "$W/e")" = 1 ] && [ "$(wc -l < "$W/e")" = 1 ] && [ ! -s "$W/o" ] \
           && [ "$(cksum < "$P/$2")" = "$_ys" ]; then ok "$1: cyriusly $_yv refuses it in the CLI's words, nothing written"
        else bad "$1: cyriusly $_yv (rc=$rc): $(head -2 "$W/e" | tr '\n' '|' | LC_ALL=C tr -c '[:print:]' '?') $(head -1 "$W/o" | LC_ALL=C tr -c '[:print:]' '?')"; fi
    done
    run "$P" --version
    if [ "$rc" -eq 1 ] && grep -qxF "$3" "$W/e"; then ok "$1: ... the CLI refuses it in the same words"
    else bad "$1: the CLI (rc=$rc): $(head -1 "$W/e" | LC_ALL=C tr -c '[:print:]' '?')"; fi
}
P="$W/y9"; rm -rf "$P"; mkdir -p "$P"
printf "$VERBATIM" > "$P/cyrius.cyml"
yuncl "Y9 an array that never closes (the verbatim repro)" cyrius.cyml "$UNCL"
YPH='[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "6.7.20"\n\n[x]\n'
for s in 'k = {a = 1\n|[x] k|Y10 an inline table' 'k = """abc\n|[x] k|Y11 a """ string' "k = '''abc\\n|[x] k|Y12 a ''' string" \
         '"""k = 1\n|a quoted key opens a string that never closes|Y13 a quoted key' '[[t]]\nk = ["a"\n|[[t]] k|Y14 an [[array]] table'; do
    body=${s%%|*}; rest=${s#*|}; what=${rest%%|*}; label=${rest#*|}
    printf "$YPH$body" > "$P/cyrius.cyml"
    ln=7; [ "$label" = "Y14 an [[array]] table" ] && ln=8
    if [ "$label" = "Y13 a quoted key" ]; then want="error: cyrius.cyml:$ln: $what (an array, inline table or \"\"\"/''' string with no end): every line after it would be read as part of it; close it"
    else want="error: cyrius.cyml:$ln: $what$TAIL"; fi
    yuncl "$label that never closes" cyrius.cyml "$want"
done
printf '\357\273\277'"$VERBATIM" > "$P/cyrius.cyml"
yuncl "Y15 the verbatim manifest behind a UTF-8 BOM (line 7, as the CLI counts it)" cyrius.cyml "$UNCL"
rm -f "$P/cyrius.cyml"; printf "$VERBATIM" > "$P/cyrius.toml"
yuncl "Y16 a legacy cyrius.toml (no cyrius.cyml) with a value that never closes" cyrius.toml "error: cyrius.toml:7: [x] k$TAIL"
rm -f "$P/cyrius.toml"
# Y19 (6.7.21): the table and key in that line come from the manifest, and are shown with every
# non-printing byte as \xNN by both — the CLI (cbt/manifest.cyr `_mf_add_shown`) and cyriusly —
# where they were printed raw: a `[x<ESC>[2J]` header cleared the screen, a `"<ESC>]0;…<BEL>"` key
# set the terminal title.
ESC=$(printf '\033'); BEL=$(printf '\007')
printf '[package]\nname = "p"\n[x\033[2J]\nk = ["a"\n' > "$P/cyrius.cyml"
yuncl "Y19 an escape-bearing table name" cyrius.cyml "error: cyrius.cyml:4: [x\\x1b[2J] k$TAIL"
printf '[package]\nname = "p"\n"\033]0;pwn\007" = ["a"\n' > "$P/cyrius.cyml"
yuncl "Y19b an escape-bearing quoted key" cyrius.cyml "error: cyrius.cyml:3: [package] \\x1b]0;pwn\\x07$TAIL"
for _yv in "use" "use 1.2.3"; do
    # shellcheck disable=SC2086
    yrun "$P" $_yv
    if grep -q "$ESC" "$W/e" "$W/o" || grep -q "$BEL" "$W/e" "$W/o"; then bad "Y19b cyriusly $_yv: a raw ESC / BEL byte from the manifest reached the terminal"
    else ok "Y19b cyriusly $_yv: no raw ESC / BEL byte reaches the terminal"; fi
done
run "$P" --version
if grep -q "$ESC" "$W/e" "$W/o" || grep -q "$BEL" "$W/e" "$W/o"; then bad "Y19b the CLI: a raw ESC / BEL byte from the manifest reached the terminal"
else ok "Y19b the CLI: no raw ESC / BEL byte reaches the terminal"; fi
rm -f "$P/cyrius.cyml"
# Y17 controls (anti-over-reach): a value that closes on a later line, and a never-closing one in
# the CYML body after `---` (prose, which the CLI never parses), are read: `use` reports the pin,
# `use 1.2.3` pins it.
for s in '[x]\nk = [\n  "a",\n]\n|Y17 a multi-line array that closes' '---\nk = ["a"\n|Y17b a never-closing value in the CYML body after ---'; do
    body=${s%%|*}; label=${s#*|}
    printf '[package]\nname = "p"\ncyrius = "6.7.20"\n'"$body" > "$P/cyrius.cyml"
    yrun "$P" use
    if [ "$rc" -eq 0 ] && grep -qxF "cyrius 6.7.20 (pinned in cyrius.cyml)" "$W/o" && [ ! -s "$W/e" ]; then ok "$label: cyriusly use reports the pin, rc 0"
    else bad "$label: cyriusly use (rc=$rc): $(head -1 "$W/e") $(head -1 "$W/o")"; fi
    yrun "$P" use 1.2.3
    if [ "$rc" -eq 0 ] && grep -qxF "Pinned cyrius.cyml to 1.2.3" "$W/o" && grep -qxF 'cyrius = "1.2.3"' "$P/cyrius.cyml"; then ok "$label: cyriusly use 1.2.3 pins it, rc 0"
    else bad "$label: cyriusly use 1.2.3 (rc=$rc): $(head -1 "$W/e") $(head -1 "$W/o")"; fi
done
rm -f "$P/cyrius.cyml"
# Y18: the legacy cyrius.toml is the manifest `cyrius` reads when nothing stands at cyrius.cyml, so
# one that cannot be read is refused by name too (6.7.20's a8, for the toml): `use` reported the
# global default, rc 0.
if [ "$ROOTUSER" = 1 ]; then
    echo "  SKIP: Y18 — running as root (uid 0 reads a mode-000 file)"; GATE_SKIPS=$((GATE_SKIPS + 1))
else
    printf '[package]\nname = "y"\ncyrius = "1.2.3"\n' > "$P/cyrius.toml"; chmod 000 "$P/cyrius.toml"
    for _yv in "use" "use 1.2.3"; do
        # shellcheck disable=SC2086
        yrun "$P" $_yv
        if [ "$rc" -eq 1 ] && grep -qxF "cyriusly: cannot read cyrius.toml: permission denied (errno 13) — \`cyrius\` refuses this manifest too" "$W/e" \
           && ! grep -q "global default" "$W/o"; then ok "Y18 a mode-000 legacy cyrius.toml (no cyrius.cyml): cyriusly $_yv refuses it by name"
        else bad "Y18 cyriusly $_yv (rc=$rc): $(head -1 "$W/e") $(head -1 "$W/o")"; fi
    done
    run "$P" --version
    if [ "$rc" -eq 1 ] && grep -qxF "error: cannot read cyrius.toml: permission denied (errno 13)" "$W/e"; then ok "Y18 ... the CLI refuses it in the same words"
    else bad "Y18 the CLI (rc=$rc): $(head -1 "$W/e")"; fi
    chmod 644 "$P/cyrius.toml"; rm -f "$P/cyrius.toml"
fi

floor=101
if [ "$ROOTUSER" = 0 ]; then floor=153; fi
echo "$G: $pass passed, $fail failed"
[ "$fail" -eq 0 ] || exit 1
[ "$pass" -ge "$floor" ] || { echo "FAIL: $G: only $pass rows ran (floor $floor)"; exit 1; }
# 6.6.11 (K1): a row that could not run makes the gate a SKIP (77), never a PASS.
if [ "$GATE_SKIPS" -gt 0 ]; then echo "SKIP: $G — $GATE_SKIPS row group(s) above could not run (root); every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $G — a manifest that exists and cannot be read is refused by name by every verb, a dependency's and a test.cyml too, and by cyriusly use; one that cannot be parsed by the pin redirect (coverage --programs excepted) and by cyriusly use; absent stays absent"
