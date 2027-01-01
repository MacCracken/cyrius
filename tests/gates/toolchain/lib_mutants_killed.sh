#!/bin/sh
# tests/gates/toolchain/lib_mutants_killed.sh — 6.7.22 (test-suite pass C, the driver)
#
# EVERY DECLARED LIB MUTANT IS KILLED BY ITS NAMED ROW, AND THE DRIVER THAT SAYS SO IS NOT BLIND.
#
# WHY. 6.7.21 killed the seven lib mutants the 6.7.20 inventory saw survive (a bounds check in
# lib/slice.cyr, an overflow trap in lib/overflow.cyr, an equal-length compare in lib/str.cyr) and
# declared them in tests/data/mutants/lib_sample.txt — a list nothing read. A test edited later could
# let one through again with every suite green. programs/dev/mutate.cyr applies each declared mutant
# alone in a scratch copy of the tree, runs its killer and requires the named row red. This gate runs
# it over the real lists at a 100 % score: one survivor, or one stale anchor, is RED.
# An UNDECLARED mutant is out of reach: the driver re-runs a record, it does not search for one.
#
# WHAT IS PINNED
#   S   the driver over a fixture tree, first — a blind driver would read every list as GREEN:
#       S1  kills: a .tcyr, a gate named by a list, a gate by its own `# mutant:` header, a one-line
#           `public` fn, a fn defined twice, a shell function, a `-` (whole file), `\n` and `\"`
#           in an anchor                                                                   -> exit 0
#       S2  an anchor that occurs 0 times, 2 times; no such fn; no such file                -> RED each
#       S3  a mutant that leaves its killer green                                          -> RED
#       S4  a killer red with nothing changed; one green whose named row is already red     -> RED
#       S5  a killer red on another row; one that names only the row's beginning            -> RED
#       S6  a mutant that does not compile; a killer that hangs past its deadline           -> RED
#       S7  each malformed declaration, an id declared twice, a `# mutant:` line below the
#           header, a source that declares none                                             -> RED
#       S8  fewer mutants read than the floor                                              -> RED
#       S9  a killer that exits 77 with nothing changed: NOT MEASURED by name, exit 77
#       S10 a src/ mutant runs against a compiler rebuilt from it, and the next mutant against the
#           unchanged one again
#       S11 a git tree: the copy is the WORKING tree (a staged and an unstaged edit, an untracked
#           file, a deletion), not HEAD
#       S12 the fixture tree is byte-identical afterwards, and no scratch directory is left
#       S13 a gate that takes a tool from build/ gets one built from the copy's source, in a tree that has
#           none and in one whose build/cyrius is older than its source; a programs/ tool's mutant is
#           compiled into it
#   L   the real lists: tests/data/mutants/*.txt (the 21 sample mutants of slice / overflow / str / regex, the
#       9 network-parser bounds, the 27 of a failed TLS handshake write, and since 6.7.23 the derive's JSON and Debug, the
#       inline enum's match, lib/unicode's UTF-8 reader, tables, properties and full lowercase, lib/regex.cyr's empty
#       iterations, the native TLS refusal log, fmt_float's exact digits and proc_kill_tree, and since 6.8.0
#       pam_unix_authenticate's nonull mode (pam.txt), the arena's fatal exit (fatal.txt) and the allocator lock's CAS
#       (alloc_lock.txt), and since 6.8.1 the native TLS certificate path search (tls_chain_search.txt)
#       and where native TLS keeps its process-long caches (tls_caches_reset.txt), and the private key it is given
#       (tls_key_pair.txt), what a TLS write's idle timeout counts (tls_idle_write.txt), how native TLS reads a
#       certificate's DER (tls_san.txt) and the message it comes in (tls_certificate_message.txt), and since 6.8.2 the
#       async resolver's id and the replies it takes (async_dns.txt) and a park's deadline when its fd is ready
#       (async_park.txt), and since 6.8.3, the hardening of the stdlib, a list for each part: the network (ws, http, net_conf,
#       encodings, tls_core, tls_messages), threads and async (threads, async, refused_clock), the system (identity,
#       flags_int_range, privilege, regression, dynlib's new lines), memory, text and time (alloc_size, alloc_refused, mmap,
#       slice, trait, collections, io_print, print_failure, str_numbers, chrono), and since 6.8.4 the bodies the platform
#       files of a module share (peer_bodies) and those several modules share (module_bodies), and since 6.8.5 the
#       number parser (f64_parse) and the group a command makes after its TERM (process_kill), and since 6.8.8 what a
#       TLS peer said and an announced second try with TLS 1.2 (tls_fallback)) and the `# mutant:` line of
#       net_parsers_read_through_slices.sh,
#       every one killed, at least FLOOR of them read
#
# MUTATION: the lines below, each a defect in the driver that this gate's S rows must name
# (`cyrius run programs/dev/mutate.cyr tests/gates/toolchain/lib_mutants_killed.sh`).
# mutant: ambiguous programs/dev/mutate.cyr _mu_edit "if (_mu_hits != 1) {" => "if (_mu_hits == 0) {" -> "S2 an anchor that occurs twice"
# mutant: survivor programs/dev/mutate.cyr _mu_judge "    if (rc == 0) {\n" => "    if (rc == 0) { return 1; }\n    if (rc == 0) {\n" -> "S3 a mutant that leaves its killer green"
# mutant: pristine programs/dev/mutate.cyr _mu_pristine "if (rc == 0) { return 0; }" => "if (rc != 77) { return 0; }" -> "S4 a killer red with nothing changed"
# mutant: anyrow programs/dev/mutate.cyr _mu_judge "if (_mu_row_red(out, m.row, tcyr) == 0) {" => "if (hc_n(out) == 0) {" -> "S5 a killer red on another row"
# mutant: norestore programs/dev/mutate.cyr _mu_one "if (sys_rename(saved, toolp) != 0) { back = 0 - 1; }" => "" -> "S10 the mutant after a src/ one"
# mutant: old_cli programs/dev/mutate.cyr _mu_worker "_mu_tools(k, env);" => "" -> "S13 a gate that drives a CLI the tree has not built"
# mutant: public_fn programs/dev/mutate.cyr _mu_defines "    if (hc_pre(l, \"public \") == 1) { l = hc_sub(l, 7, hc_n(l)); }\n" => "" -> "S1 seven kills"
# mutant: headcopy programs/dev/mutate.cyr _mu_copy "while (i < vec_len(over)) {" => "while (i < 0) {" -> "S11 the working tree"
# Under scripts/stub-sweep.sh's stubs the driver does not build: RED.
# CHANGELOG [6.7.22]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=lib_mutants_killed
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
for t in git timeout; do
    command -v $t > /dev/null 2>&1 || { echo "SKIP: $G: no $t on PATH (the driver needs it)"; exit 77; }
done
FLOOR=951   # what the lists of tests/data/mutants/ and the gates' headers it reads declared at 6.8.8; raise it as they grow
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM
FAILS=0
ok() { echo "  ok: $1"; }
bad() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }

( cd "$ROOT" && "$CC" < programs/dev/mutate.cyr > "$D/mutate" 2> "$D/mutate.err" ) && [ -s "$D/mutate" ] \
    || { echo "FAIL: $G: programs/dev/mutate.cyr did not build: $(grep -m1 '^error' "$D/mutate.err")"; exit 1; }
chmod +x "$D/mutate"
mkdir "$D/tmp"

# ── S: the driver over a fixture tree ─────────────────────────────────────────────────────────────
FX="$D/fx"
mkdir -p "$FX/lib" "$FX/src" "$FX/build" "$FX/tests/tcyr/fx" "$FX/tests/gates/fx"
cp "$CC" "$FX/build/cycc" && chmod +x "$FX/build/cycc" || { echo "FAIL: $G: cannot stage the fixture compiler"; exit 1; }
cat > "$FX/lib/m.cyr" <<'EOF'
fn clamp(x): i64 {
    if (x > 10) { return 10; }
    return x;
}
fn twin(x): i64 {
    x = x + 1;
    x = x + 1;
    return x;
}
public fn one(): i64 { return 1; }
#ifdef M_OTHER
fn armed(): i64 {
    return 70;
}
#endif
#ifndef M_OTHER
fn armed(): i64 {
    return 7;
}
#endif
fn quoted(): i64 {
    var s = "q";
    return load8(s);
}
fn steps(n): i64 {
    var k = 0;
    while (k < n) {
        k = k + 1;
    }
    return k;
}
var TOP = 5;
EOF
# not the real compiler: built in its place, so a gate that compiles with it goes red
printf 'syscall(1, 1, "nothing", 7);\nsyscall(60, 0);\n' > "$FX/src/main.cyr"
cat > "$FX/tests/tcyr/fx/m.tcyr" <<'EOF'
include "lib/m.cyr"
var fails = 0;
fn row(got, want, name, n) {
    if (got != want) { syscall(1, 2, "  FAIL: ", 8); syscall(1, 2, name, n); syscall(1, 2, " (got other)\n", 13); fails = 1; }
    return 0;
}
row(clamp(11), 10, "clamp caps", 10);
row(clamp(3), 3, "clamp keeps", 11);
row(twin(1), 3, "twin adds two", 13);
row(one(), 1, "one", 3);
row(armed(), 7, "armed", 5);
row(quoted(), 113, "quoted", 6);
row(steps(3), 3, "steps", 5);
row(TOP, 5, "TOP", 3);
syscall(60, fails);
EOF
sed 's/row(one(), 1,/row(one(), 2,/' "$FX/tests/tcyr/fx/m.tcyr" > "$FX/tests/tcyr/fx/red.tcyr"
sed 's/row(one(), 1,/row(one(), 2,/; s/syscall(60, fails)/syscall(60, 0)/' "$FX/tests/tcyr/fx/m.tcyr" > "$FX/tests/tcyr/fx/liar.tcyr"
HEAD='ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap '"'"'rm -rf "$T"'"'"' EXIT
cd "$ROOT"
printf '"'"'include "lib/m.cyr"\nsyscall(60, clamp(50));\n'"'"' > "$T/p.cyr"
"$CC" < "$T/p.cyr" > "$T/p" 2> /dev/null; chmod +x "$T/p"
[ "$(head -c 4 "$T/p" | od -An -tx1 | tr -d '"' \\\\n'"')" = 7f454c46 ] || { echo "  FAIL: the probe is no ELF"; exit 1; }
rc=0; "$T/p" || rc=$?
[ "$rc" = 10 ] || { echo "  FAIL: clamp(50) is $rc, want 10"; exit 1; }
verdict() {
    echo PASS
}
verdict'
{ echo '#!/bin/sh'; echo '# a fixture gate that declares its own mutants'
  echo '# mutant: own lib/m.cyr clamp "return 10;" => "return 12;" -> "clamp(50) is 12"'
  echo '# mutant: shfn tests/gates/fx/own.sh verdict "echo PASS" => "echo \"  FAIL: no verdict\"; exit 1" -> "no verdict"'; echo "$HEAD"; } > "$FX/tests/gates/fx/own.sh"
{ echo '#!/bin/sh'; echo "$HEAD"; echo '# mutant: late lib/m.cyr clamp "return 10;" => "return 12;" -> "clamp(50) is 12"'; } > "$FX/tests/gates/fx/late.sh"
printf '#!/bin/sh\necho "SKIP: fx - this host has no such thing"\nexit 77\n' > "$FX/tests/gates/fx/skips.sh"
printf '#!/bin/sh\necho "RED row of a gate in another format"\ngrep -q "return 10;" lib/m.cyr\n' > "$FX/tests/gates/fx/redword.sh"

# mu LABEL WANT-RC LIST-TEXT WANT-LINE... — one list file, run; every WANT-LINE is a fixed string of
# the driver's output. The fixture tree is --tree; nothing else is named.
mu() {
    _l=$1; _want=$2; printf '%s\n' "$3" > "$D/l.txt"; shift 3
    _run "$_l" "$_want" "$D/l.txt" "$@"
}
_run() {
    _l=$1; _want=$2; _src=$3; shift 3; _rc=0
    TMPDIR="$D/tmp" CYCC='' "$D/mutate" --tree "$FX" ${MUOPT:-} "$_src" > "$D/out" 2>&1 || _rc=$?
    _miss=""
    for _w in "$@"; do grep -qF -- "$_w" "$D/out" || _miss="$_w"; done
    if [ "$_rc" = "$_want" ] && [ -z "$_miss" ]; then ok "$_l"
    else bad "$_l: exit $_rc (want $_want)${_miss:+, no line '$_miss'}: $(tail -n +2 "$D/out" | tr '\n' ' ' | cut -c1-300)"; fi
}
( cd "$FX" && find . -type f | LC_ALL=C sort | xargs cksum ) > "$D/before"
T=fx/m.tcyr

mu "S1 seven kills by a .tcyr and a gate a list names" 0 "# a comment, and a blank line

k1 lib/m.cyr clamp \"x > 10\" => \"x > 11\" -> $T \"clamp caps\"
k2 lib/m.cyr one \"1\" => \"2\" -> $T \"one\"
k3 lib/m.cyr armed \"return 7;\" => \"return 8;\" -> $T \"armed\"
k4 lib/m.cyr - \"var TOP = 5;\" => \"var TOP = 6;\" -> $T \"TOP\"
k5 lib/m.cyr quoted \"\\\"q\\\";\\n    return\" => \"\\\"r\\\";\\n    return\" -> $T \"quoted\"
k6 lib/m.cyr clamp \"return 10;\" => \"return 12;\" -> tests/gates/fx/own.sh \"clamp(50) is 12\"
k7 lib/m.cyr twin \"x = x + 1;\\n    return\" => \"return\" -> $T \"twin adds two\"" \
    "killed k1 " "killed k2 " "killed k3 " "killed k4 " "killed k5 " "killed k6 " "killed k7 " "GREEN - 7 of 7"
_run "S1 a gate's own \`# mutant:\` header lines, their killer itself, one in a shell function" 0 tests/gates/fx/own.sh \
    "killed own lib/m.cyr clamp [tests/gates/fx/own.sh] clamp(50) is 12" "killed shfn tests/gates/fx/own.sh verdict "
mu "S2 an anchor that occurs nowhere" 1 "a lib/m.cyr clamp \"x > 9\" => \"x > 8\" -> $T \"clamp caps\"" "STALE ANCHOR: <old> occurs 0 times in clamp"
mu "S2 an anchor that occurs twice" 1 "a lib/m.cyr twin \"x = x + 1;\" => \"\" -> $T \"twin adds two\"" "STALE ANCHOR: <old> occurs 2 times in twin"
mu "S2 an anchor only another fn holds, no such fn, no such file" 1 "a lib/m.cyr clamp \"return 1;\" => \"\" -> $T \"one\"
b lib/m.cyr clam \"x > 10\" => \"\" -> $T \"one\"
c lib/n.cyr clamp \"x > 10\" => \"\" -> $T \"one\"" \
    "a lib/m.cyr clamp: STALE ANCHOR" "STALE ANCHOR: no fn \`clam\` in lib/m.cyr" "STALE ANCHOR: no file lib/n.cyr"
mu "S3 a mutant that leaves its killer green" 1 "a lib/m.cyr clamp \"x > 10\" => \"x >= 10\" -> $T \"clamp caps\"" "SURVIVED: [tests/tcyr/$T] is green" "RED - 0 of 1"
mu "S4 a killer red with nothing changed" 1 "a lib/m.cyr clamp \"x > 10\" => \"x > 11\" -> fx/red.tcyr \"clamp caps\"" "PRISTINE RED: [tests/tcyr/fx/red.tcyr] the killer is red with nothing changed: exited 1"
mu "S4 a killer that exits 0 with its named row already red" 1 "a lib/m.cyr one \"1\" => \"3\" -> fx/liar.tcyr \"one\"" "PRISTINE RED: [tests/tcyr/fx/liar.tcyr] exit 0, and yet a red row: one"
mu "S5 a killer red on another row" 1 "a lib/m.cyr clamp \"x > 10\" => \"x > 11\" -> $T \"clamp keeps\"" "WRONG ROW: [tests/tcyr/$T] exited 1" "not red: clamp keeps"
mu "S5 a label's beginning is not the label" 1 "a lib/m.cyr clamp \"x > 10\" => \"x > 11\" -> $T \"clamp\"" "WRONG ROW: "
mu "S5 a gate's row in another format (RED ...), printed with nothing changed" 1 "a lib/m.cyr clamp \"return 10;\" => \"\" -> tests/gates/fx/redword.sh \"row of a gate\"" "PRISTINE RED: "
MUOPT="--timeout 2"
mu "S6 a mutant that does not compile, a killer past its deadline" 1 "a lib/m.cyr clamp \"return x;\" => \"return nosuch;\" -> $T \"clamp keeps\"
b lib/m.cyr steps \"k = k + 1;\" => \"k = k + 0;\" -> $T \"steps\"" "a lib/m.cyr clamp: NO BUILD: " "b lib/m.cyr steps: TIMED OUT"
MUOPT=""
E="lib/m.cyr clamp \"x > 10\" => \"x > 11\" ->"
mu "S7 malformed declarations, an id declared twice" 1 "a lib/m.cyr clamp
b lib/m.cyr clamp x > 10 => \"\" -> $T \"r\"
c lib/m.cyr clamp \"x > 10 => -> $T
d lib/m.cyr clamp \"x\\t\" => \"\" -> $T \"r\"
e lib/m.cyr clamp \"\" => \"y\" -> $T \"r\"
f lib/m.cyr clamp \"x > 10\" => \"x > 10\" -> $T \"r\"
g lib/m.cyr clamp \"x > 10\" \"x > 11\" -> $T \"r\"
h lib/m.cyr clamp \"x > 10\" => \"x > 11\" $T \"r\"
i $E \"r\"
j $E fx/m.cyr \"r\"
k $E $T \"\"
l $E $T \"clamp caps\" more
m $E $T \"clamp caps\"
m $E $T \"clamp caps\"" \
    ":1: malformed" ":2: malformed" ":3: malformed" ":4: malformed" ":5: malformed" ":6: malformed" ":7: malformed" ":8: malformed" \
    ":9: malformed" ":10: malformed" ":11: malformed" ":12: malformed" ":14: the id m is declared twice" "killed m " "RED - 1 of 1"
_run "S7 a \`# mutant:\` line below a gate's header" 1 tests/gates/fx/late.sh "below the gate's leading comment block is not read"
_run "S7 a source that declares none" 1 tests/gates/fx/skips.sh "declares no mutant"
MUOPT="--floor 2"
mu "S8 fewer mutants read than the floor" 1 "a $E $T \"clamp caps\"" "RED floor: 1 mutant(s) read, under the floor of 2"
MUOPT=""
mu "S9 a killer that cannot run here" 77 "a $E tests/gates/fx/skips.sh \"r\"
b $E $T \"clamp caps\"" "NOT MEASURED a lib/m.cyr clamp" "SKIP: fx - this host has no such thing" "killed b " "SKIP - 1 of 2"
mu "S10 a src/ mutant reaches its gate through a rebuilt compiler" 1 "a src/main.cyr - \"nothing\\\", 7\" => \"less\\\", 4\" -> tests/gates/fx/own.sh \"the probe is no ELF\"
b src/main.cyr - \"syscall(60, 0);\" => \"syscall(60, ;\" -> tests/gates/fx/own.sh \"the probe is no ELF\"" \
    "killed a src/main.cyr - " "b src/main.cyr -: NO BUILD: src/main.cyr does not compile"
mu "S10 the mutant after a src/ one runs on the unchanged compiler" 0 "a src/main.cyr - \"nothing\\\", 7\" => \"less\\\", 4\" -> tests/gates/fx/own.sh \"the probe is no ELF\"
b $E $T \"clamp caps\"" "killed a " "killed b "
( cd "$FX" && find . -type f | LC_ALL=C sort | xargs cksum ) > "$D/after"
if cmp -s "$D/before" "$D/after" && [ -z "$(ls -A "$D/tmp")" ]; then ok "S12 the tree is byte-identical and no scratch directory is left"
else bad "S12 the driver wrote the tree it was given, or left its scratch: $(diff "$D/before" "$D/after" | head -3 | tr '\n' ' ') $(ls -A "$D/tmp" | tr '\n' ' ')"; fi

# S13: the copy's build/cyrius is its own cbt/'s, over a tree of its own (S12's stays as it is)
FX0=$FX; FX="$D/fxc"; cp -R "$FX0" "$FX"; mkdir "$FX/cbt"
printf 'syscall(1, 1, "cli one\\n", 8);\nsyscall(60, 0);\n' > "$FX/cbt/cyrius.cyr"
printf '%s\n' '#!/bin/sh' 'cd "$(dirname "$0")/../../.." || exit 1' \
    '[ -x build/cyrius ] || { echo "SKIP: fx - no CLI built"; exit 77; }' \
    'if [ "$(build/cyrius)" = "cli one" ]; then echo "  ok: the CLI"; exit 0; fi' 'echo "  FAIL: the CLI"; exit 1' > "$FX/tests/gates/fx/cli.sh"
CLIM="a cbt/cyrius.cyr - \"cli one\" => \"cli two\" -> tests/gates/fx/cli.sh \"the CLI\""
mu "S13 a gate that drives a CLI the tree has not built" 0 "$CLIM" "killed a cbt/cyrius.cyr"
printf '#!/bin/sh\necho cli old\n' > "$FX/build/cyrius"; chmod +x "$FX/build/cyrius"
mu "S13 ... and one older than its source" 0 "$CLIM" "killed a cbt/cyrius.cyr"
mkdir "$FX/programs"; sed 's/cli one/fmt one/' "$FX/cbt/cyrius.cyr" > "$FX/programs/cyrfmt.cyr"
sed 's|build/cyrius|build/cyrfmt|g; s/cli one/fmt one/' "$FX/tests/gates/fx/cli.sh" > "$FX/tests/gates/fx/fmt.sh"
mu "S13 a programs/ tool the tree has not built" 0 "a programs/cyrfmt.cyr - \"fmt one\" => \"fmt two\" -> tests/gates/fx/fmt.sh \"the CLI\"" "killed a programs/cyrfmt.cyr"
printf 'syscall(60, ;\n' > "$FX/cbt/cyrius.cyr"
mu "S13 a CLI that does not build ends the run, by name" 2 "b $E $T \"clamp caps\"" "cbt/cyrius.cyr does not compile"
FX=$FX0

# S11: HEAD holds neither the anchors nor the killer, and holds a file the working tree does not
_g() { git -C "$FX" -c user.name=x -c user.email=x@example.invalid -c commit.gpgsign=false "$@" > /dev/null 2>&1; }
cp "$FX/lib/m.cyr" "$D/m.cyr"; cp "$FX/tests/tcyr/fx/m.tcyr" "$D/m.tcyr"; rm "$FX/tests/tcyr/fx/m.tcyr"
sed 's/x > 10/x > 9999/; s/var TOP = 5/var TOP = 4/' "$D/m.cyr" > "$FX/lib/m.cyr"; echo 'fn gone(): i64 { return 0; }' > "$FX/lib/gone.cyr"
if _g init -q && _g add -f . && _g commit -q -m x; then
    sed 's/var TOP = 5/var TOP = 4/' "$D/m.cyr" > "$FX/lib/m.cyr"; _g add lib/m.cyr   # the clamp edit staged
    cp "$D/m.cyr" "$FX/lib/m.cyr"; cp "$D/m.tcyr" "$FX/tests/tcyr/fx/m.tcyr"; rm "$FX/lib/gone.cyr"
    mu "S11 the working tree is what is copied: staged, unstaged, untracked and deleted" 1 "a $E $T \"clamp caps\"
b lib/m.cyr - \"var TOP = 5;\" => \"var TOP = 6;\" -> $T \"TOP\"
c lib/gone.cyr gone \"return 0;\" => \"return 1;\" -> $T \"one\"" "killed a " "killed b " "no file lib/gone.cyr"
else bad "S11 the fixture repository could not be made"; fi

if [ "$FAILS" != 0 ]; then
    echo "FAIL: $G ($FAILS) - the driver misjudges the fixture tree, so the real lists are not run: its verdict would prove nothing"
    exit 1
fi

# ── L: the real lists ─────────────────────────────────────────────────────────────────────────────
rc=0
LISTS=$( cd "$ROOT" && find tests/data/mutants -name '*.txt' | LC_ALL=C sort )
# A third of the processors, 3 to 8 at once: 740 lines at 3 take the gate past its 900 s; many of them wait, not work.
J=$(( $(nproc 2> /dev/null || echo 9) / 3 )); [ "$J" -ge 3 ] || J=3; [ "$J" -le 8 ] || J=8
( cd "$ROOT" && TMPDIR="$D/tmp" CYCC="$CC" "$D/mutate" --tree "$ROOT" --jobs "${LIB_MUTANTS_JOBS:-$J}" --floor "$FLOOR" \
    $LISTS tests/gates/memory/net_parsers_read_through_slices.sh ) > "$D/out" 2>&1 || rc=$?
grep '^  ' "$D/out"
if [ "$rc" = 0 ]; then ok "L every declared mutant is killed by its named row ($(tail -1 "$D/out"); floor $FLOOR)"
else bad "L the driver exited $rc: $(tail -1 "$D/out")"; fi
if [ "$FAILS" = 0 ]; then echo "PASS: $G"; exit 0; fi
echo "FAIL: $G ($FAILS)"
exit 1
