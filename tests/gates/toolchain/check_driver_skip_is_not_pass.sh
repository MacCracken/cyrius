#!/bin/sh
# tests/gates/toolchain/check_driver_skip_is_not_pass.sh — 6.6.9 (bite 11)
#
# A CHECK-DRIVER ROW THAT DID NOT RUN ITS CHECK SAYS SKIP, IS COUNTED AS A SKIP, AND UNDER
# CYRIUS_CHECK_NO_SKIP=1 IS A FAILURE.
#
# THE DEFECT. 86 rows in programs/checks/*.cyr answered "the tool / host / fixture I need is
# missing" with `_check(label, 0)` — a `skip:` note, then a green `PASS:` line and +1 on the
# passed count. `cyrius_check linker` with no build/cyrld printed
#     skip: build/cyrld not present
#     PASS: cyrld cross-module link
#     1 passed, 0 failed (1 total)
# and exited 0: a run that exercised nothing read exactly like one that exercised everything.
# That blocked the obvious fix for CI's hand-copied driver gates (delegate the CI step to the
# driver row): the old inline CI step FAILED on a missing tool, the driver row PASSED on it,
# so delegating would have turned a red CI into a silent green.
#
# THE FIX (programs/checks/main.cyr `_skip`). A SKIP row prints `SKIP: <row> — <why>`, is
# tallied as `N skipped` in the final line (`P passed, F failed, S skipped (T total)` — the
# `passed, F failed` and `(T total)` shapes that release-gate.sh and check_targeted_run_selects
# read are unchanged), and never touches the passed count. CYRIUS_CHECK_NO_SKIP=1 — what CI
# runs its delegated steps under — scores every SKIP as a FAIL that names why the row could not
# run; any value other than 1/0/empty is refused (exit 2) so a typo cannot silently mean "off".
#
# AXES
#   1  a row whose prerequisite is missing: SKIP line, no PASS line, `0 passed, 0 failed,
#      1 skipped (1 total)`, exit 0
#   2  the same row under CYRIUS_CHECK_NO_SKIP=1: FAIL line, the reason, `1 failed`, exit != 0
#   3  CYRIUS_CHECK_NO_SKIP=yes is refused with exit 2, naming the variable, running nothing;
#      =0 and empty behave as unset
#   4  POSITIVE CONTROL — a row that CAN run still PASSes under CYRIUS_CHECK_NO_SKIP=1 (a
#      strict mode that failed everything would satisfy axis 2 and be useless)
#   5  STRUCTURAL RATCHET 0 — no `_check(<row>, 0)` in programs/checks/*.cyr sits right after a
#      print of a skip message (the old shape); the detector is self-tested on that shape, and
#      a floor on `_skip(` calls keeps the scan from going vacuous
#
# MUTATIONS (each RED; ledger measured when this gate was written):
#   M1 `_skip` scores the row as a PASS (G_PASS + 1, `PASS:` line)       -> axis 1 RED
#   M2 `_read_no_skip` always returns 0 (strict mode ignored)             -> axis 2 RED
#   M3 `_read_no_skip` accepts any value as "on"                         -> axis 3 RED
#   M4 the linker row's `_skip` restored to `_p("  skip: …"); _check(label, 0)` -> axes 1, 5 RED
#   M5 `_skip` under NO_SKIP scores every row, not just skips, as failed
#      (G_NO_SKIP makes `_tally` fail everything)                          -> axis 4 RED
#
# ⛔ 6.6.11 (K1, K3) — THE SHELL-GATE HALF, AND THE EMPTY SELECTION.
# K1: a SHELL gate had no way to say "I could not run" but `echo SKIP; exit 0`, and both paths
# that run one — the driver's `_gate` (programs/checks/main.cyr) and check.sh's `_chk_gate` —
# scored rc 0 as PASS and everything else as FAIL, so 57 whole-gate SKIPs (and ~50 gates that
# skipped an axis) were PASSes and CYRIUS_CHECK_NO_SKIP never reached a shell gate at all.
# Exit 77 (automake's SKIP) is now "could not run its check": a SKIP row by default, a FAIL
# under CYRIUS_CHECK_NO_SKIP=1, in BOTH paths; check.sh reads the variable with the driver's
# 1/0/unset/refuse contract. K3: `CYRIUS_CHECK_NO_SKIP=1 ./drv <suite>` over a row that
# tallied NOTHING printed `0 passed, 0 failed, 0 skipped (0 total)` and exited 0 — the mode
# every CI-delegated step runs in. A selected suite that ran no rows now fails, by name.
#   6  the DRIVER path: a scratch driver whose object-init row is ONE `_gate(...)` over a fake
#      gate that exits 77 — SKIP row / `1 skipped` / exit 0 by default, SKIP REFUSED + FAIL
#      under NO_SKIP=1; `--gate-row` (the same `_gate_score`) agrees, and honours NO_SKIP too
#   7  the CHECK.SH path: the real scripts/check.sh over a fake bucket {a 77 gate, a 0 gate},
#      run through the real driver's `--run-gate` supervisor — SKIP result, `skipped: 1`, the
#      SKIPPED list, rc 0 and NOT `ALL GREEN` by default; FAIL + rc != 0 under NO_SKIP=1 with
#      the 0 gate still PASS (positive control); `=yes` refused with rc 2, running nothing
#   8  the EMPTY SELECTION: a scratch driver whose object-init row tallies nothing exits != 0
#      and names the suite, default and strict; the real row still exits 0 (axis 4)
#   9  the DRIVER'S SKIPS IN CHECK.SH'S VERDICT: the real check.sh full-run path (cut after the
#      driver block, the driver call narrowed to object-init) over the axis-6 driver — the
#      driver exits 0 over its SKIP, and check.sh still counts it (`+ 1 driver row(s)`), lists
#      the gate script, and says GREEN-with-SKIPPED, never ALL GREEN; strict = FAIL, 0 skips
#  10  the scripts/ gates check.sh registers (sign-efi, qemu-boot — outside the tests/gates
#      sweep): sign-efi-gate with no openssl exits 77; none prints SKIP then exits 0. 6.8.4: qemu-boot-gate runs here
#      too, on a PATH with no emulator: 77 with each emulator named, a FAIL under CYRIUS_REQUIRE_BOOT=1; an emulator
#      without its firmware, no cross compiler: 77 with its name; and a cross compiler that is there and fails is a FAIL. That one was a SKIP,
#      "cycc_aarch64 not built", so a broken aarch64 kernel build was one more tool to install. And its verdict is about
#      the tree, not about the shell: with every compile mode and target selector set there it says the same, line for line
# MUTATIONS (6.6.11, each RED; measured):
#   M6 `_gate_score` drops its 77 branch (77 -> `_check` -> FAIL)          -> axis 6 RED
#   M7 `_gate` calls `_check` directly again (bypasses `_gate_score`)      -> axis 6 RED
#   M8 check.sh's `_chk_gate` 77 branch removed (77 -> the FAIL arm)       -> axis 7 RED
#   M9 `_chk_read_no_skip` never called (NO_SKIP ignored by check.sh)       -> axis 7 RED
#   M10 main()'s `only >= 0 && G_TOTAL == 0` check removed                  -> axis 8 RED
#   M11 `_skip` never calls `_skip_report` (the driver writes no report)    -> axis 9 RED
#   M12 check.sh never reads the report back (driver rc alone again)        -> axis 9 RED
#   M13 `_gate` no longer sets `_G_SKIP_SUBJECT` (the prose label is listed) -> axis 9 RED
#   M14 sign-efi-gate.sh's openssl skip back to `exit 0`                   -> axis 10 RED (both halves)
#   M15 qemu-boot-gate.sh's qemu-absent skip back to `exit 0`              -> axis 10 RED
# mutant: boot_skip_is_0 scripts/qemu-boot-gate.sh - "    exit 77\nfi\necho \"PASS: qemu boot gate\"" => "    exit 0\nfi\necho \"PASS: qemu boot gate\"" -> "axis 10: qemu-boot-gate.sh with no emulator"
# mutant: boot_not_required scripts/qemu-boot-gate.sh no_boot "= \"1\" ]; then" => "= \"2\" ]; then" -> "axis 10: qemu-boot-gate.sh with no emulator under CYRIUS_REQUIRE_BOOT=1"
# mutant: boot_no_firmware_is_red scripts/qemu-boot-gate.sh rv_boot "    if grep 'Unable to find the RISC-V BIOS' \"$T/rv.qemu\" > /dev/null; then return 1; fi\n" => "" -> "axis 10: qemu-boot-gate.sh with a qemu-system-riscv64 that has no firmware"
# mutant: boot_takes_the_shells_target scripts/qemu-boot-gate.sh - "unset CYRIUS_TARGET_WIN CYRIUS_TARGET_EFI" => "unset CYRIUS_TARGET_EFI" -> "axis 10: qemu-boot-gate.sh with a mode and a target in the shell"
# mutant: boot_takes_the_shells_mode scripts/qemu-boot-gate.sh - "unset CYRIUS_BOUNDS CYRIUS_POISON" => "unset CYRIUS_POISON" -> "axis 10: qemu-boot-gate.sh with a mode and a target in the shell"
# mutant: boot_broken_compiler_skips scripts/qemu-boot-gate.sh cross "    if grep -E \"not found.*$4\\$\" \"$T/build.out\" > /dev/null; then return 1; fi\n" => "    return 1\n" -> "axis 10: qemu-boot-gate.sh with a cycc_aarch64 that fails"
#
#  12  (6.8.2) no tests/gates script says PASS over a leg that did not run. 97 did, exit 0, on a box without an emulator, a
#      tool or a user that is not root, which axis 11 cannot see: the leg's line is far above the end. They count the leg
#      where it is skipped and exit 77 behind the FAIL exit. 12a reads the PASS lines, 12b what is said of a leg
# mutant: counted_skip_passes tests/gates/codegen/by_value_arg_copy.sh - "echo \"PASS by_value_arg_copy\"" => "echo \"PASS by_value_arg_copy ($skips skipped)\"" -> "axis 12: a tests/gates script says PASS over"
# mutant: named_skip_passes tests/gates/codegen/cx_array_initializer.sh - "$rows rows: host, cx, aarch64 under qemu" => "$rows rows: host, cx; aarch64 not run" -> "axis 12: a tests/gates script says PASS over"
# mutant: leg_skip_passes tests/gates/platform/riscv64_syscall_routes.sh - "a SKIP, not a PASS)\"; exit 77; fi" => "a SKIP, not a PASS)\"; fi" -> "axis 12: a tests/gates script says that a leg"
#  13  (6.8.2) no tests/gates script calls a missing emulator a failure: five gates counted a red row for no qemu-aarch64 and
#      no wine, and then one more for each program they could not run (`exit 127, want 6`). Asked for by name
#      (CYRIUS_REQUIRE_BOOT=1, CYRIUS_ALLOC_VM=1) it is one
# mutant: missing_emulator_is_red tests/gates/diagnostics/float_truth_test_warn.sh - "|| { HAVE_WINE=0; echo \"  SKIP: the PE runs (wine is not installed; the compiles still run)\"; " => "|| { HAVE_WINE=0; bad \"wine is not installed\"; " -> "axis 13: a tests/gates script calls"
set -e
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac   # run from a scratch dir
NAME=check_driver_skip_is_not_pass
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: mktemp -d"; exit 1; }
trap 'rm -rf "$D"' EXIT
FAILS=0
_fail() { echo "  FAIL: $1"; FAILS=$((FAILS + 1)); }
strip_ansi() { sed 's/\x1b\[[0-9;]*m//g'; }

[ -x "$CC" ] || { echo "FAIL: $NAME — no compiler at $CC"; exit 1; }
# Build the driver from THIS tree's source (never a stale build/cyrius_check).
( cd "$ROOT" && cat programs/checks/main.cyr | "$CC" > "$D/drv" 2>"$D/drv.err" ) \
    || { cat "$D/drv.err"; echo "FAIL: $NAME — the check driver does not compile"; exit 1; }
chmod +x "$D/drv"
cp "$D/drv" "$D/drv0"

# A scratch ROOT: the driver takes its root from its cwd. It holds build/cycc and nothing else,
# so the linker row's build/cyrld is missing (a SKIP) while the object-init row — which needs
# only build/cycc — can run (axis 4).
R="$D/root"
mkdir -p "$R/build"
cp "$CC" "$R/build/cycc"
run() {  # $1 = out file, rest = env assignments then the row
    _o=$1; shift
    _rc=0
    ( cd "$R" && env "$@" "$D/drv" "$ROW" ) > "$_o.raw" 2>&1 || _rc=$?
    strip_ansi < "$_o.raw" > "$_o"
    echo "$_rc" > "$_o.rc"
}
TALLY_RE='^[0-9]+ passed, [0-9]+ failed, [0-9]+ skipped \([0-9]+ total\)$'

echo "axis 1: a row whose prerequisite is missing is a SKIP, not a PASS"
ROW=linker
run "$D/a1" CYRIUS_CHECK_NO_SKIP=
[ "$(cat "$D/a1.rc")" = 0 ] || _fail "axis 1: a SKIP-only run exited $(cat "$D/a1.rc"), expected 0 (a SKIP is not a failure by default)"
grep -q '^  SKIP: cyrld cross-module link — build/cyrld not present$' "$D/a1" \
    || _fail "axis 1: no 'SKIP: cyrld cross-module link — build/cyrld not present' line"
grep -q '^  PASS: ' "$D/a1" && _fail "axis 1: a row that did not run printed PASS"
grep -qx '0 passed, 0 failed, 1 skipped (1 total)' "$D/a1" \
    || _fail "axis 1: tally is '$(grep -E 'passed,' "$D/a1" | tail -1)', expected '0 passed, 0 failed, 1 skipped (1 total)'"
grep -qE "$TALLY_RE" "$D/a1" || _fail "axis 1: the tally line lost its 'P passed, F failed, S skipped (T total)' shape"

echo "axis 2: under CYRIUS_CHECK_NO_SKIP=1 the same row is a FAIL that says why"
run "$D/a2" CYRIUS_CHECK_NO_SKIP=1
[ "$(cat "$D/a2.rc")" != 0 ] || _fail "axis 2: CYRIUS_CHECK_NO_SKIP=1 with a missing build/cyrld exited 0"
grep -q '^  FAIL: cyrld cross-module link$' "$D/a2" || _fail "axis 2: no 'FAIL: cyrld cross-module link' line"
grep -q 'SKIP REFUSED.*build/cyrld not present' "$D/a2" || _fail "axis 2: the failure does not say which prerequisite was missing"
grep -qx '0 passed, 1 failed, 0 skipped (1 total)' "$D/a2" \
    || _fail "axis 2: tally is '$(grep -E 'passed,' "$D/a2" | tail -1)', expected '0 passed, 1 failed, 0 skipped (1 total)'"

echo "axis 3: an unrecognised CYRIUS_CHECK_NO_SKIP value is refused; 0 and empty mean off"
run "$D/a3" CYRIUS_CHECK_NO_SKIP=yes
[ "$(cat "$D/a3.rc")" = 2 ] || _fail "axis 3: CYRIUS_CHECK_NO_SKIP=yes exited $(cat "$D/a3.rc"), expected 2"
grep -q "CYRIUS_CHECK_NO_SKIP.*'yes'" "$D/a3" || _fail "axis 3: the refusal does not name the variable and the value"
grep -q 'Audit' "$D/a3" && _fail "axis 3: a refused CYRIUS_CHECK_NO_SKIP still started the run"
run "$D/a3z" CYRIUS_CHECK_NO_SKIP=0
{ [ "$(cat "$D/a3z.rc")" = 0 ] && grep -qx '0 passed, 0 failed, 1 skipped (1 total)' "$D/a3z"; } \
    || _fail "axis 3: CYRIUS_CHECK_NO_SKIP=0 does not behave as unset (rc $(cat "$D/a3z.rc"))"

echo "axis 4: positive control — a row that can run still PASSes in strict mode"
ROW=object-init
run "$D/a4" CYRIUS_CHECK_NO_SKIP=1
[ "$(cat "$D/a4.rc")" = 0 ] || _fail "axis 4: the object-init row (needs only build/cycc) exited $(cat "$D/a4.rc") under CYRIUS_CHECK_NO_SKIP=1"
grep -qx '1 passed, 0 failed, 0 skipped (1 total)' "$D/a4" \
    || _fail "axis 4: tally is '$(grep -E 'passed,' "$D/a4" | tail -1)', expected '1 passed, 0 failed, 0 skipped (1 total)'"

echo "axis 5: no row scores a skip as _check(<row>, 0) (ratchet 0)"
# The detector: a `_check(<x>, 0);` whose own line, or the run of print-only lines right above
# it, prints a string containing skip/SKIP. A LABEL that says "skips" is not a print, so
# `_check("cyrfmt skips {/} …", fail)` is not a hit.
detect() {
    awk '
    function isprint(l) { return l ~ /^[ \t]*((_p|println|print_num)\(.*\);[ \t]*)+$/ }
    function skipmsg(l) { return l ~ /(_p|println)\("[^"]*(skip|SKIP)/ }
    FNR == 1 { split("", line) }
    { line[FNR] = $0 }
    /_check\(.*, 0\);/ && $0 !~ /^[ \t]*#/ {
        hit = skipmsg($0)
        j = FNR - 1
        while (!hit && j > 0 && isprint(line[j])) { if (skipmsg(line[j])) hit = 1; j-- }
        if (hit) print FILENAME ":" FNR
    }' "$@"
}
printf '    if (x) {\n        _p("  skip: ");\n        _p(CC_PATH);\n        println(" not present");\n        _check(label, 0);\n        return 0;\n    }\n    if (y) { _p("  skip: z missing"); println(""); _check(label, 0); return 0; }\n    _check("cyrfmt skips {/} x", 0);\n' > "$D/selftest.cyr"
NST=$(detect "$D/selftest.cyr" | grep -c . || true)
[ "$NST" = 2 ] || _fail "axis 5: the detector found $NST of the 2 planted skip-as-pass shapes (and must not flag a label saying 'skips')"
detect "$ROOT"/programs/checks/*.cyr > "$D/hits" || true
NH=$(grep -c . "$D/hits" || true)
[ "$NH" = 0 ] || { _fail "axis 5: $NH row(s) still score a skip as a pass:"; sed 's/^/      /' "$D/hits"; }
NSK=$(grep -hE '(^|[^A-Za-z0-9_])_skip\(' "$ROOT"/programs/checks/*.cyr | grep -vcE '^[[:space:]]*#|fn _skip' || true)
[ "$NSK" -ge 80 ] || _fail "axis 5: only $NSK _skip( call(s) in programs/checks/ (floor 80) — the scan read nothing, or skips were turned back into passes"

# ── 6.6.11: scratch drivers built from THIS tree with one row body swapped ─────────────────
# `mkdrv <out> <replacement>` copies programs/checks/ into a scratch source tree (lib/ is a
# symlink — nothing under $ROOT is written), replaces the `_object_init_gate();` call inside
# `fn _row_object_init` with <replacement>, and builds it. The row is the SAME one `object-init`
# selects, so the real selector, run loop and verdict code run around it.
mkdrv() {
    _t="$D/src_$1"
    mkdir -p "$_t/programs"
    cp -R "$ROOT/programs/checks" "$_t/programs/"
    ln -s "$ROOT/lib" "$_t/lib"
    awk -v rep="$2" '
        /^fn _row_object_init\(/ { inrow = 1 }
        inrow && /_object_init_gate\(\);/ { print rep; hit = 1; next }
        inrow && /^}/ { inrow = 0 }
        { print }
        END { if (!hit) exit 3 }' "$ROOT/programs/checks/main.cyr" > "$_t/programs/checks/main.cyr" \
        || { _fail "mkdrv $1: fn _row_object_init no longer calls _object_init_gate(); — re-anchor this gate"; return 1; }
    ( cd "$_t" && cat programs/checks/main.cyr | "$CC" > "$D/$1" 2>"$D/$1.err" ) \
        || { cat "$D/$1.err"; _fail "mkdrv $1: the scratch driver does not compile"; return 1; }
    chmod +x "$D/$1"
}
mkdir -p "$R/tests/gates/zzskip"
printf '#!/bin/sh\necho "SKIP: zzskip/s77 — the fake tool is not installed"\nexit 77\n' > "$R/tests/gates/zzskip/s77.sh"
printf '#!/bin/sh\necho "PASS: zzskip/ok"\nexit 0\n' > "$R/tests/gates/zzskip/ok.sh"

echo "axis 6: the DRIVER path — a shell gate's exit 77 is a SKIP row, a FAIL under NO_SKIP=1"
if mkdrv drv77 '    _gate("zz fake skip gate", "tests/gates/zzskip/s77.sh");'; then
    cp "$D/drv77" "$D/drv"
    ROW=object-init
    run "$D/a6" CYRIUS_CHECK_NO_SKIP=
    [ "$(cat "$D/a6.rc")" = 0 ] || _fail "axis 6: a gate that exited 77 made the default run exit $(cat "$D/a6.rc"), expected 0 (a SKIP is not a failure by default)"
    grep -q '^  SKIP: zz fake skip gate — the gate exited 77' "$D/a6" || _fail "axis 6: no 'SKIP: zz fake skip gate — the gate exited 77' row"
    grep -q '^  PASS: zz fake skip gate' "$D/a6" && _fail "axis 6: a gate that exited 77 was scored PASS"
    grep -q '^  FAIL: zz fake skip gate' "$D/a6" && _fail "axis 6: a gate that exited 77 was scored FAIL by default"
    grep -qx '0 passed, 0 failed, 1 skipped (1 total)' "$D/a6" \
        || _fail "axis 6: tally is '$(grep -E 'passed,' "$D/a6" | tail -1)', expected '0 passed, 0 failed, 1 skipped (1 total)'"
    run "$D/a6s" CYRIUS_CHECK_NO_SKIP=1
    [ "$(cat "$D/a6s.rc")" != 0 ] || _fail "axis 6: under CYRIUS_CHECK_NO_SKIP=1 a gate that exited 77 still exited 0"
    grep -q 'SKIP REFUSED.*the gate exited 77' "$D/a6s" || _fail "axis 6: under NO_SKIP=1 the failure does not say the gate exited 77"
    grep -qx '0 passed, 1 failed, 0 skipped (1 total)' "$D/a6s" \
        || _fail "axis 6: strict tally is '$(grep -E 'passed,' "$D/a6s" | tail -1)', expected '0 passed, 1 failed, 0 skipped (1 total)'"
    cp "$D/drv0" "$D/drv"
fi
# `--gate-row` — the one-gate mode other gates use to drive the real `_gate_run` path.
for mode in default strict; do
    _v=; [ "$mode" = strict ] && _v=1
    _rc=0
    ( cd "$R" && env CYRIUS_CHECK_NO_SKIP=$_v "$D/drv0" --gate-row tests/gates/zzskip/s77.sh ) > "$D/a6g.raw" 2>&1 || _rc=$?
    strip_ansi < "$D/a6g.raw" > "$D/a6g"
    if [ "$mode" = default ]; then
        { [ "$_rc" = 0 ] && grep -q '^  SKIP: tests/gates/zzskip/s77.sh' "$D/a6g"; } \
            || _fail "axis 6: --gate-row over a 77 gate: rc $_rc, expected 0 and a SKIP row"
    else
        { [ "$_rc" != 0 ] && grep -q '^  FAIL: tests/gates/zzskip/s77.sh' "$D/a6g"; } \
            || _fail "axis 6: --gate-row over a 77 gate under NO_SKIP=1: rc $_rc, expected != 0 and a FAIL row"
    fi
done

echo "axis 7: the CHECK.SH path — _chk_gate scores 77 as SKIP, and reads CYRIUS_CHECK_NO_SKIP"
# The REAL scripts/check.sh and the REAL driver (its `--run-gate` supervisor passes 77 through)
# over a fake bucket, in a scratch root. CYRIUS_HOME is set, so check.sh stages no home.
W7="$D/w7"
mkdir -p "$W7/scripts" "$W7/build" "$W7/programs/checks" "$W7/lib" "$W7/tests/gates/zzskip" "$W7/home"
cp "$ROOT/scripts/check.sh" "$W7/scripts/check.sh"
cp "$ROOT/VERSION" "$W7/"
: > "$W7/lib/placeholder.cyr"
: > "$W7/programs/checks/placeholder.cyr"
printf '#!/bin/sh\nexit 0\n' > "$W7/build/cycc"; chmod +x "$W7/build/cycc"
cp "$D/drv0" "$W7/build/cyrius_check"
touch -d '2038-01-01' "$W7/build/cyrius_check"
cp "$R/tests/gates/zzskip/s77.sh" "$R/tests/gates/zzskip/ok.sh" "$W7/tests/gates/zzskip/"
printf '_chk_gate "$ROOT/tests/gates/zzskip/s77.sh"\n_chk_gate "$ROOT/tests/gates/zzskip/ok.sh"\n' >> "$W7/scripts/check.sh"
run7() {  # $1 = out, $2 = CYRIUS_CHECK_NO_SKIP value
    _rc=0
    ( cd "$W7" && env CYRIUS_HOME="$W7/home" CYRIUS_CHECK_NO_SKIP="$2" sh scripts/check.sh zzskip ) \
        > "$1.raw" 2>&1 || _rc=$?
    strip_ansi < "$1.raw" > "$1"
    echo "$_rc" > "$1.rc"
}
run7 "$D/a7" ""
[ "$(cat "$D/a7.rc")" = 0 ] || _fail "axis 7: check.sh with a 77 gate exited $(cat "$D/a7.rc") by default, expected 0"
grep -q 'SKIP (exit 77.*zzskip/s77.sh' "$D/a7" || _fail "axis 7: check.sh printed no SKIP line for the 77 gate"
grep -q 'FAILED (exit 77)' "$D/a7" && _fail "axis 7: check.sh scored the 77 gate as a FAILURE by default"
grep -q '^  skipped:     1 ' "$D/a7" || _fail "axis 7: the summary does not count 1 skipped gate"
grep -q '^    tests/gates/zzskip/s77.sh$' "$D/a7" || _fail "axis 7: the summary's SKIPPED list does not name the 77 gate"
grep -q '2 of 2 produced a result, 0 NOT RUN' "$D/a7" || _fail "axis 7: a SKIP was not counted as a result (bookkeeping: $(grep 'produced a result' "$D/a7"))"
grep -q 'ALL GREEN' "$D/a7" && _fail "axis 7: a run with a SKIPPED gate still says ALL GREEN"
run7 "$D/a7s" 1
[ "$(cat "$D/a7s.rc")" != 0 ] || _fail "axis 7: under CYRIUS_CHECK_NO_SKIP=1 check.sh with a 77 gate exited 0"
grep -q 'SKIP REFUSED.*zzskip/s77.sh' "$D/a7s" || _fail "axis 7: under NO_SKIP=1 check.sh does not say the SKIP was refused"
grep -qE '^    FAIL tests/gates/zzskip/s77.sh$' "$D/a7s" || _fail "axis 7: under NO_SKIP=1 the 77 gate is not listed as FAILED"
grep -qE '^    FAIL tests/gates/zzskip/ok.sh$' "$D/a7s" && _fail "axis 7: under NO_SKIP=1 the PASSING gate was failed too (positive control)"
run7 "$D/a7y" yes
[ "$(cat "$D/a7y.rc")" = 2 ] || _fail "axis 7: CYRIUS_CHECK_NO_SKIP=yes made check.sh exit $(cat "$D/a7y.rc"), expected 2"
grep -q "CYRIUS_CHECK_NO_SKIP.*'yes'" "$D/a7y" || _fail "axis 7: check.sh's refusal does not name the variable and the value"
grep -q 'zzskip/' "$D/a7y" && _fail "axis 7: a refused CYRIUS_CHECK_NO_SKIP still ran a gate"

echo "axis 8: a selected suite that ran NO rows is a failure, default and strict"
if mkdrv drvempty '    # (emptied by check_driver_skip_is_not_pass.sh axis 8)'; then
    for _v in "" 1; do
        _rc=0
        ( cd "$R" && env CYRIUS_CHECK_NO_SKIP=$_v "$D/drvempty" object-init ) > "$D/a8.raw" 2>&1 || _rc=$?
        strip_ansi < "$D/a8.raw" > "$D/a8"
        [ "$_rc" != 0 ] || _fail "axis 8: an object-init row that tallied nothing exited 0 (CYRIUS_CHECK_NO_SKIP='$_v')"
        grep -q "^FAIL: suite 'object-init' ran no rows" "$D/a8" \
            || _fail "axis 8: no \"FAIL: suite 'object-init' ran no rows\" line (CYRIUS_CHECK_NO_SKIP='$_v')"
    done
fi

echo "axis 9: the driver's own SKIP rows reach check.sh's verdict (--skip-report)"
# The REAL scripts/check.sh full-run path, cut after its driver-verdict block (the shell-gate
# list that follows is replaced by one passing gate), over the axis-6 scratch driver whose
# object-init row is a 77 gate. The ONE edit to check.sh is a selector on the driver call, so
# the run is one row, not the whole suite; the reading, counting and verdict are check.sh's.
if [ -x "$D/drv77" ]; then
    W9="$D/w9"
    mkdir -p "$W9/scripts" "$W9/build" "$W9/programs/checks" "$W9/lib" "$W9/tests/gates/zzskip" "$W9/home" "$W9/tmp"
    cp "$ROOT/VERSION" "$W9/"
    : > "$W9/lib/placeholder.cyr"
    : > "$W9/programs/checks/placeholder.cyr"
    printf '#!/bin/sh\nexit 0\n' > "$W9/build/cycc"; chmod +x "$W9/build/cycc"
    cp "$D/drv77" "$W9/build/cyrius_check"
    touch -d '2038-01-01' "$W9/build/cyrius_check"
    cp "$R/tests/gates/zzskip/s77.sh" "$R/tests/gates/zzskip/ok.sh" "$W9/tests/gates/zzskip/"
    if awk '
        /^_chk_run_bg "\$CHECK_BIN" --skip-report "\$_CHK_DRV_SKIPS_F"$/ { print $0 " object-init"; call = 1; next }
        /^# v6\.2\.28 D7: the bare-metal kernel BOOT gate/ { cut = 1; exit }
        { print }
        END { if (!call || !cut) exit 3 }' "$ROOT/scripts/check.sh" > "$W9/scripts/check.sh"; then
        printf '_chk_gate "$ROOT/tests/gates/zzskip/ok.sh"\n' >> "$W9/scripts/check.sh"
        run9() {  # $1 = out, $2 = CYRIUS_CHECK_NO_SKIP value
            _rc=0
            # CYRIUS_CHECK_JOBS=1: this axis edits and cuts the SERIAL driver call; the parallel
            # run (6.7.0, the default) scores the driver through the same _chk_driver_result.
            ( cd "$W9" && env CYRIUS_HOME="$W9/home" TMPDIR="$W9/tmp" CYRIUS_CHECK_NO_SKIP="$2" CYRIUS_CHECK_JOBS=1 sh scripts/check.sh ) \
                > "$1.raw" 2>&1 || _rc=$?
            strip_ansi < "$1.raw" > "$1"
            echo "$_rc" > "$1.rc"
        }
        run9 "$D/a9" ""
        [ "$(cat "$D/a9.rc")" = 0 ] || _fail "axis 9: a full run whose only driver row SKIPPED exited $(cat "$D/a9.rc"), expected 0"
        grep -q '^  SKIP: zz fake skip gate — the gate exited 77' "$D/a9" || _fail "axis 9: the scratch driver printed no SKIP row (the run did not reach it)"
        grep -q '^  skipped:     1 (0 shell gate(s) exited 77 + 1 driver row(s)' "$D/a9" \
            || _fail "axis 9: the summary does not count the driver's SKIP ($(grep '^  skipped:' "$D/a9"))"
        grep -q '^    (driver row) tests/gates/zzskip/s77.sh$' "$D/a9" || _fail "axis 9: the SKIPPED list does not name the driver row's gate script"
        grep -q 'GREEN, with 1 gate(s) SKIPPED' "$D/a9" || _fail "axis 9: no 'GREEN, with 1 gate(s) SKIPPED' verdict"
        grep -q 'ALL GREEN' "$D/a9" && _fail "axis 9: a run whose driver SKIPPED a row still says ALL GREEN"
        grep -q '1 of 1 produced a result, 0 NOT RUN' "$D/a9" || _fail "axis 9: the shell-gate bookkeeping moved ($(grep 'produced a result' "$D/a9"))"
        [ -z "$(ls -A "$W9/tmp")" ] || _fail "axis 9: the skip report was left behind in TMPDIR: $(ls -A "$W9/tmp" | tr '\n' ' ')"
        # Strict: the driver fails the row itself, writes no report line, and check.sh says FAIL.
        run9 "$D/a9s" 1
        [ "$(cat "$D/a9s.rc")" != 0 ] || _fail "axis 9: under NO_SKIP=1 a driver row that could not run left check.sh at rc 0"
        grep -q '^  skipped:     0 ' "$D/a9s" || _fail "axis 9: under NO_SKIP=1 a refused SKIP was ALSO counted as a skip ($(grep '^  skipped:' "$D/a9s"))"
    else
        _fail "axis 9: scripts/check.sh no longer has the '_chk_run_bg \"\$CHECK_BIN\" --skip-report \"\$_CHK_DRV_SKIPS_F\"' call or the D7 boot-gate comment after it — re-anchor this gate"
    fi
else
    _fail "axis 9: no axis-6 scratch driver to run"
fi

echo "axis 10: the scripts/ gates check.sh registers exit 77, not 0, when they cannot run"
# The K1 sweep derived its list from tests/gates/; scripts/sign-efi-gate.sh (no openssl) and
# scripts/qemu-boot-gate.sh (no qemu, or no aarch64 kernel) printed SKIP and exited 0 — PASS.
# Behavioural half: sign-efi-gate under a PATH holding only `dirname` (it asks for openssl
# before anything else). Structural half: no registered scripts/ gate prints SKIP and then
# exits 0 (same line, or the next line) — the detector is self-tested on both shapes.
mkdir -p "$D/p10"
ln -s "$(command -v dirname)" "$D/p10/dirname"
_rc=0
env PATH="$D/p10" /bin/sh "$ROOT/scripts/sign-efi-gate.sh" > "$D/a10" 2>&1 || _rc=$?
[ "$_rc" = 77 ] || _fail "axis 10: sign-efi-gate.sh with no openssl exited $_rc, expected 77 ($(head -1 "$D/a10"))"
skip0() {
    awk '
    /SKIP/ && /exit 0([^0-9]|$)/ && $0 !~ /^[ \t]*#/ { print FILENAME ":" FNR; prev = ""; next }
    prev != "" && /^[ \t]*exit 0[ \t]*;?[ \t]*$/ { print FILENAME ":" FNR }
    { prev = ($0 ~ /^[ \t]*echo .*SKIP/ && $0 !~ /^[ \t]*echo[ \t]+["'"'"']?(PASS|FAIL)/) ? $0 : "" }' "$@"
}
printf 'x || { echo "SKIP a"; exit 0; }\n    echo "SKIP: b"\n    exit 0\n    echo "SKIP c"; exit 77\n# SKIP then exit 0 in prose\necho "PASS: g (0 SKIP rows)"\nexit 0\n' > "$D/skip0.sh"
N10=$(skip0 "$D/skip0.sh" | grep -c . || true)
[ "$N10" = 2 ] || _fail "axis 10: the detector found $N10 of the 2 planted SKIP-then-exit-0 shapes (and must not flag exit 77, a comment, or a PASS line that mentions SKIP)"
SG=$(grep -oE '^_chk_gate "\$ROOT/scripts/[^"]+"' "$ROOT/scripts/check.sh" | sed 's|^_chk_gate "\$ROOT/||; s|"$||')
[ -n "$SG" ] || _fail "axis 10: check.sh registers no scripts/ gate — the scan read nothing"
for _g in $SG; do skip0 "$ROOT/$_g"; done > "$D/a10hits"
[ ! -s "$D/a10hits" ] || { _fail "axis 10: a registered scripts/ gate prints SKIP and exits 0:"; sed 's/^/      /' "$D/a10hits"; }
# qemu-boot-gate.sh, run in a copy that holds this tree's CLI and compilers. The PATH holds what the script calls and no
# emulator; the home is empty, so the CLI finds no cross compiler but the copy's.
B="$D/b10"
mkdir -p "$B/build" "$B/scripts" "$B/programs" "$D/pq" "$D/home10"
cp "$ROOT/cyrius.cyml" "$ROOT/VERSION" "$B/"; cp -r "$ROOT/lib" "$B/lib"
cp "$ROOT/scripts/qemu-boot-gate.sh" "$B/scripts/"; cp "$ROOT"/programs/boot_*.cyr "$B/programs/"
_tools="dirname mktemp rm sed grep tail head tr cat cmp sleep timeout python3"
for _t in $_tools; do
    ln -s "$(command -v $_t)" "$D/pq/$_t" || _fail "axis 10: no $_t on PATH"
done
cp "$CC" "$B/build/cycc"
( cd "$ROOT" && "$CC" < cbt/cyrius.cyr > "$B/build/cyrius" 2> "$D/b10.err" ) || _fail "axis 10: cbt/cyrius.cyr does not build: $(grep -m1 '^error' "$D/b10.err")"
# driver-names: the two cross compilers whose bare-metal targets the boot gate builds
for _a in aarch64 riscv64; do
    ( cd "$ROOT" && "$CC" < "src/main_$_a.cyr" > "$B/build/cycc_$_a" 2> "$D/b10.err" ) || _fail "axis 10: src/main_$_a.cyr does not build: $(grep -m1 '^error' "$D/b10.err")"
done
chmod +x "$B"/build/*
# boot10 <row> <exit code> <text of the output> [<variable>=<value>]..
boot10() {
    _rc=0; _row=$1; _want=$2; _text=$3; shift 3
    env -u CYRIUS_REQUIRE_BOOT PATH="$D/pq" HOME="$D/home10" CYRIUS_HOME="$D/home10" CYRIUS_RESOLVED=1 "$@" \
        /bin/sh "$B/scripts/qemu-boot-gate.sh" > "$D/a10b" 2>&1 || _rc=$?
    [ "$_rc" = "$_want" ] && grep -qF -- "$_text" "$D/a10b" \
        || { _fail "axis 10: qemu-boot-gate.sh $_row exited $_rc, expected $_want and '$_text':"; sed 's/^/      /' "$D/a10b" | tail -4; }
}
boot10 "with no emulator" 77 "x86_64's kernel was NOT booted: no qemu-system-x86_64 (package qemu-system-x86)"
grep -qF "riscv64's kernel was NOT booted: no qemu-system-riscv64 (package qemu-system-riscv)" "$D/a10b" \
    || _fail "axis 10: qemu-boot-gate.sh with no emulator names x86_64's alone"
boot10 "with no emulator under CYRIUS_REQUIRE_BOOT=1" 1 "FAIL: qemu-system-x86_64 absent" CYRIUS_REQUIRE_BOOT=1
printf '#!/bin/sh\necho "qemu-system-riscv64: Unable to find the RISC-V BIOS \\"opensbi\\"" >&2\nexit 1\n' > "$D/pq/qemu-system-riscv64"
chmod +x "$D/pq/qemu-system-riscv64"
boot10 "with a qemu-system-riscv64 that has no firmware" 77 "riscv64's kernel was NOT booted: no firmware for qemu-system-riscv64"
rm "$D/pq/qemu-system-riscv64"
# A machine that says the kernel's word for what QEMU's own loader takes, an ELF32. Each of CYRIUS_KERNEL_BASE, _ELF64_KERNEL,
# _BOUNDS, _COVERAGE, _PIE and of the targets but agnos's, left in the environment alone, turned the script red.
cat > "$D/pq/qemu-system-x86_64" <<'EOQ'
#!/bin/sh
while [ $# -gt 1 ]; do
    case $1 in -kernel) k=$2 ;; -serial) s=${2#file:} ;; esac
    shift
done
[ "$(head -c 5 "$k" | tail -c 4)" = "$(printf 'ELF\001')" ] && echo AGNOS > "$s"
EOQ
chmod +x "$D/pq/qemu-system-x86_64"
boot10 "with an x86_64 emulator alone" 77 "BOOT OK: kernel executed, serial emitted 'AGNOS'"
cp "$D/a10b" "$D/a10plain"
boot10 "with a mode and a target in the shell" 77 "BOOT OK: kernel executed, serial emitted 'AGNOS'" \
    CYRIUS_KERNEL=1 CYRIUS_KERNEL_BASE=0x300000 CYRIUS_KERNEL_FLAT=1 CYRIUS_ELF64_KERNEL=1 \
    CYRIUS_BOUNDS=1 CYRIUS_POISON=1 CYRIUS_COVERAGE=1 CYRIUS_DCE=1 CYRIUS_PIE=1 CYRIUS_WX=0 \
    CYRIUS_TARGET_WIN=1 CYRIUS_TARGET_EFI=1 CYRIUS_TARGET_AGNOS=1 CYRIUS_MACHO=1 CYRIUS_MACHO_ARM=1
cmp -s "$D/a10plain" "$D/a10b" || { _fail "axis 10: qemu-boot-gate.sh with a mode and a target in the shell does not say what it says without:"; diff "$D/a10plain" "$D/a10b" | sed 's/^/      /' | head -6; }
rm "$D/pq/qemu-system-x86_64"
# driver-names: the two cross compilers whose bare-metal targets the boot gate builds
for _a in aarch64 riscv64; do
    mv "$B/build/cycc_$_a" "$D/cc10"
    boot10 "with no cycc_$_a" 77 "SKIP $_a shape-check"
    printf '#!/bin/sh\necho "error: refused" >&2\nexit 1\n' > "$B/build/cycc_$_a"; chmod +x "$B/build/cycc_$_a"
    boot10 "with a cycc_$_a that fails" 1 "FAIL: --target=$_a-bare-metal-elf build:"
    mv -f "$D/cc10" "$B/build/cycc_$_a"
done

# 6.6.11 (B11 part 2): the same rule over EVERY tests/gates script, now that each owner converted
# its whole-gate skips to exit 77. Two line shapes are not gate control flow and are skipped by
# rule: a `printf '...'` that WRITES a fixture (this gate's own and gates_never_write_tree.sh's
# planted skip0.sh), and the detector's awk pattern itself.
echo "axis 11: no tests/gates script prints SKIP and then exits 0"
find "$ROOT/tests/gates" -name '*.sh' | sort > "$D/a11files"
N11=$(grep -c . "$D/a11files" || true)
[ "$N11" -ge 290 ] || _fail "axis 11: found only $N11 gate scripts under tests/gates (floor 290) — the scan read too little"
: > "$D/a11hits"
for _g in $(cat "$D/a11files"); do skip0 "$_g"; done | while IFS=: read -r _f _n; do
    _l=$(sed -n "${_n}p" "$_f")
    case "$_l" in
        *"printf '"*) continue ;;
        *'/SKIP/ &&'*) continue ;;
    esac
    echo "$_f:$_n: $_l"
done > "$D/a11hits"
[ ! -s "$D/a11hits" ] || { _fail "axis 11: a tests/gates script prints SKIP and exits 0 (a skip must be exit 77):"; sed "s|^$ROOT/|      |" "$D/a11hits"; }

echo "axis 12: no tests/gates script says PASS over a leg that did not run"
# 12a: a PASS line that owns up to it, by a skip count or in words
owned() { grep -HnE '(echo|printf) ["'"'"']?PASS.*(\$[{]?[A-Za-z_]*(skip|SKIP)|SKIPPED|NOT RUN|[^A-Za-z]not run|not executed)' "$@" | grep -vE '^[^:]*:[0-9]*:[[:space:]]*#' || true; }
printf 'echo "PASS: g ($skips legs skipped)"\n[ "$f" = 0 ] && { echo "PASS g: $rows rows, ${GATE_SKIPS} skipped"; exit 0; }\necho "PASS: g (15 rows: host; aarch64 not run, no qemu-aarch64)"\necho "PASS g (axes 1-5 SKIPPED)"\n# echo "PASS ($skips)"\necho "PASS: a skip-only summary is a SKIP"\necho "SKIP: $skips leg(s)"\n' > "$D/owned.sh"
N12=$(owned "$D/owned.sh" | grep -c . || true)
[ "$N12" = 4 ] || _fail "axis 12: the reader found $N12 of the 4 planted PASS lines that own up to a skipped leg (and must not flag a comment, a SKIP line or a PASS line that only says skip)"
owned $(cat "$D/a11files") | grep -vF ":printf 'echo " > "$D/a12hits" || true   # the fixture above
[ ! -s "$D/a12hits" ] || { _fail "axis 12: a tests/gates script says PASS over a skipped leg (exit 77 is a SKIP):"; sed "s|^$ROOT/|      |" "$D/a12hits" | cut -c1-200; }
# 12b: a line that says a leg did not run, and no `exit 77` below it, so what the gate ends with is a PASS. The leg's line
# says SKIP, NOT RUN or `not run:`, or a variable does, or it prints drv_legs's legs.skip; a FAIL or PASS line, an axis's
# title and a fixture are none
unended() {
    awk '
    function out() { if (leg > end) print f ":" leg ": " text }
    FNR == 1 { out(); f = FILENAME; leg = 0; end = 0 }
    /^[ \t]*#/ || /printf \047/ || (/^[ \t]*(sed|grep)[ \t]/ && !/legs\.skip/) { next }
    /(^|[;{|&]|then|else)[ \t]*exit 77/ { end = FNR }
    /"([^"\\]|\\.)*(PASS|FAIL)/ || /echo "axis/ { next }
    /echo[ \t]+"(([^"\\]|\\.)*[^A-Za-z_$"\\])?(SKIP|SKIPPED|NOT RUN|not run:|not executed)([^A-Za-z_]|$)/ ||
    /ok[ \t]+"([^"\\]|\\.)*(run SKIPPED|NOT RUN|not run:)/ ||
    /[A-Za-z_0-9]="([^"\\]|\\.)*(SKIPPED|NOT RUN|[A-Za-z0-9] not run:)/ ||
    /echo[ \t]+" *(skip|note)[: ]([^"\\]|\\.)*(axis|row|not run|skipped|not found|cannot|no )/ || /sed .*legs\.skip/ { leg = FNR; text = $0 }
    END { out() }' "$@"
}
mkdir "$D/u"
printf 'command -v q || { echo "SKIP: g: no q"; exit 77; }\nif q; then r; else echo "  SKIP: the q leg"; fi\necho "PASS: g"\n' > "$D/u/bad1.sh"
printf 'q || echo "  (5) NOT RUN: no q here"\n[ "$f" = 0 ] || exit 1\necho "PASS: g"\n' > "$D/u/bad2.sh"
printf 'sed "s/^/  /" "$T/cc/legs.skip"\necho "PASS: g"\n' > "$D/u/bad3.sh"
printf 'q || { ok "R $r: the note (run SKIPPED: no q)"; }\necho "SKIP is said above (exit 77: a SKIP, not a PASS)"\n' > "$D/u/bad4.sh"
printf 'q || echo "  skip axis 9: no q on this host"\necho "PASS: g"\n' > "$D/u/bad5.sh"
printf 'q || echo "  note: no q, so its answers were not compared"\necho "PASS: g"\n' > "$D/u/bad6.sh"
printf 'q || legs="; row F1 not run: no q"\necho "PASS: g: $n rows$legs"\n' > "$D/u/bad7.sh"
printf 'q || { echo "  SKIP: the q leg"; n=1; }\n[ "$n" = 0 ] || { echo "SKIP: g"; exit 77; }\necho "PASS: g"\n' > "$D/u/good1.sh"
printf 'q || { echo "SKIP: g: no q"\n  exit 77; }\n# echo "  SKIP: a leg"\necho "axis 3: a file the driver grades SKIP"\necho "PASS: g: a SKIP is no pass"\n' > "$D/u/good2.sh"
got=$(unended "$D"/u/*.sh | sed 's|.*/\([a-z0-9]*\)\.sh:.*|\1|' | tr '\n' ' ')
[ "$got" = "bad1 bad2 bad3 bad4 bad5 bad6 bad7 " ] || _fail "axis 12: of the planted gates the reader names '$got', want bad1 to bad7: each says that a leg did not run and ends in PASS"
unended $(cat "$D/a11files") > "$D/a12legs"
[ ! -s "$D/a12legs" ] || { _fail "axis 12: a tests/gates script says that a leg did not run and has no exit 77 below it, so it ends in PASS:"; sed "s|^$ROOT/|      |" "$D/a12legs" | cut -c1-200; }

echo "axis 13: no tests/gates script calls a missing emulator a failure"
emured() {
    grep -HnE '(bad|fail|_bad|_fail) "|FAIL' "$@" | grep -vE '^[^:]*:[0-9]*:[[:space:]]*#' \
        | grep -E '(qemu-[a-z0-9_-]+|wine)[^"]{0,40}(not installed|missing|absent|not found)' | grep -vE 'CYRIUS_[A-Z_0-9]+=1' || true
}
printf 'command -v wine || bad "the PE runs: wine is not installed"\necho "  FAIL five rows: qemu-aarch64 is missing"\n# bad "wine is not installed"\necho "FAIL: g: qemu-system-x86_64 absent but CYRIUS_REQUIRE_BOOT=1"\necho "FAIL: g: qemu-riscv64 absent but CYRIUS_REQUIRE_RV64=1"\necho "  SKIP: the PE runs (wine is not installed)"\nbad "exit 1 under wine, want 0"\n' > "$D/emured.sh"
N13=$(emured "$D/emured.sh" | grep -c . || true)
[ "$N13" = 2 ] || _fail "axis 13: the reader found $N13 of the 2 planted rows that call a missing emulator a failure (and must not flag a comment, a SKIP, a run that asks for it, or a red row about what ran)"
emured $(cat "$D/a11files") | grep -vF ":printf 'command -v wine" > "$D/a13hits" || true   # the fixture above
[ ! -s "$D/a13hits" ] || { _fail "axis 13: a tests/gates script calls a missing emulator a failure (it is a SKIP, exit 77):"; sed "s|^$ROOT/|      |" "$D/a13hits" | cut -c1-200; }

echo ""
if [ "$FAILS" -gt 0 ]; then
    echo "FAIL: $NAME — $FAILS check(s) failed"
    exit 1
fi
echo "PASS: $NAME (a missing prerequisite is a SKIP row and a SKIP count, a FAIL under CYRIUS_CHECK_NO_SKIP=1, $NSK skip sites, 0 scored as passes; a shell gate's exit 77 is a SKIP in both the driver and check.sh; the driver's SKIPs reach check.sh's verdict; an empty selection fails; no scripts/ or tests/gates script prints SKIP then exits 0, and none says PASS over a skipped leg)"
exit 0
