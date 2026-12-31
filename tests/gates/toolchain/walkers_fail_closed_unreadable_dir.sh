#!/bin/sh
# Gate: every tree walker FAILS, by name, on a directory it cannot list (6.6.10, bite 15).
#
# THE DEFECT. lib/fs.cyr's dir_list folded an open or getdents error into "an empty
# directory" on every arm (Linux getdents64, Darwin getdirentries, agnos, the Windows
# FindFirstFileW lister), and is_dir — an open+getdents probe — answered 0 for a directory
# the caller could not read, so each walker took an unreadable subdirectory for a FILE,
# filtered it out by extension, and never tried to list it. Measured on 6.6.9 in a project
# with a failing tests/bad/fails.tcyr and a misformatted src/bad/x.cyr, after
# `chmod 000 tests/bad src/bad`:
#   `cyrius test`  "1 passed, 1 failed" rc 1  →  "1 passed, 0 failed" rc 0
#   `cyrius audit` rc 1 (fmt FAIL, 2 lint warnings)  →  rc 0, "ok: format clean", "ok: lint clean"
# (`cyrius coverage` rose 50 % → 100 % the same way; that is coverage_corpus_and_failopen.sh
# axes 15-17.)
#
# THE FIX. lib/fs.cyr: an error channel (dir_list_checked / dir_walk_checked /
# find_files_checked) and a stat-based is_dir (a directory you cannot read is still a
# directory). Every walker in cbt/, lib/audit_walk.cyr and the programs lists through it and
# fails by name. The lister arms themselves run on every host in
# tests/tcyr/crossos/fs_walk_fails_closed.tcyr.
#
# AXES (each: exit status, the directory named, and no green verdict)
#   W0  control: the READABLE fixture — test "1 passed, 1 failed" rc 1; audit fmt FAIL
#   W1  `cyrius test`            (bare auto-discover)   tests/bad unreadable
#   W2  `cyrius test tests`      (the directory form — `cyrius tests tests` until 6.7.6)
#   W3  `cyrius audit`           src/bad unreadable — fmt and lint walkers
#   W4  `cyrius fuzz`            fuzz/sub unreadable
#   W5  `cyrius bench benches`   benches/sub unreadable
#   W6  `cyrius deps --lock`     lib/nested unreadable — no lock written
#   W7  `cyrius deps --verify`   lib/nested unreadable after a clean lock
#   W8  `cyrius clean`           build/ unreadable
#   W9  cyrius_type_audit        src/ unreadable
#   W10 cyriusly list            <home>/versions unreadable
#   W11 `cyrius smoke`           tests/smcyr (the harness ROOT) unreadable
#   W12 `cyrius soak 1`          tests/scyr (the harness ROOT) unreadable
# plus ABSENT-root controls (any uid) — a directory that does not exist is an empty scope,
# never "cannot list": the first cut of this bite turned absence into an error in three
# walkers (6.6.10 bite 15 review), and these rows pin that it did not stay that way:
#   A1  `cyrius soak 1`, no tests/ at all          → rc 0 (was "cannot list …: tests/tcyr")
#   A2  `cyrius deps --lock` / `--verify`, no lib/ → rc 0 (was an unlisted-dir lock refusal)
#   A3  cyrius_type_audit outside a full checkout  → rc 0 (was nine ENOENT errors)
#   A4  programs/vidya.cyr vidya_load_dir on a path that does not exist → 0 entries (was -1);
#       W13 (non-root) is its unreadable-directory half → -1, named
# The soak rows use a one-file "compiler" whose output is its own executable, so the
# self-host fixpoint soak runs first holds trivially and the rows isolate the walkers.
# Every row needs a mode-000 directory and a non-root user (root reads one), so under uid 0
# (the AGNOS CI container) they SKIP, by name; W0 still runs.
#
# PROVEN RED: this gate run against the 6.6.9 tree (6d12c1e6, build/cycc unchanged) fails 17
# of its 20 original checks — every W1-W10 row; only the two W0 controls and W7's premise
# pass. The review rows are proven against the bite's first cut (b39ca4f4): W11 and W12
# fail against its `file_exists` harness-root guard, and A1-A4 fail against the
# absent-is-an-error walkers.
#
# Re-run by programs/dev/mutate.cyr (6.7.22), each walker's own step undone: is_dir asking open(2) again, the
# lister's open error read as an empty directory, the corpus walk / lock / verify / clean / type audit / version
# list going on without it, the smoke and soak roots probed by open(2), and each absent root made an error.
# mutant: is_dir_opens lib/fs.cyr is_dir "    if (sys_stat(&cpath, &st) != 0) { return 0; }\n    if ((load32(&st + STAT_MODE) & 0xF000) == 0x4000) { return 1; }" => "    var fd = sys_open(&cpath, O_RDONLY | O_DIRECTORY, 0);\n    if (fd >= 0) { sys_close(fd); return 1; }" -> "W1 `cyrius test` with tests/bad unreadable: rc 1"
# mutant: open_error_empty lib/fs.cyr _fs_list "O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0);\n    if (fd < 0) { return fd; }" => "O_RDONLY | O_DIRECTORY | O_CLOEXEC, 0);\n    if (fd < 0) { return 0; }" -> "…names it"
# mutant: corpus_uncounted cbt/commands/tests.cyr _corpus_walk_d "store64(fcnt, load64(fcnt) + 1);" => "" -> "W4 `cyrius fuzz` with fuzz/sub unreadable"
# mutant: fmt_goes_on lib/audit_walk.cyr - "            AW_FMT_ERRORS = AW_FMT_ERRORS + 1;\n            vec_push(AW_FMT_ERROR_FILES, _aw_unlisted_note(dir, _awlr));\n" => "" -> "…and never 'ok: format clean'"
# mutant: lint_goes_on lib/audit_walk.cyr - "            AW_LINT_ERRORS = AW_LINT_ERRORS + 1;\n            vec_push(AW_LINT_ERROR_FILES, _aw_unlisted_note(dir, _awlr));\n" => "" -> "…and never 'ok: lint clean'"
# mutant: lock_partial cbt/deps/lock.cyr cmd_deps_lock "if (_deps_lock_unlisted != 0) {" => "if (_deps_lock_unlisted < 0) {" -> "W6 `cyrius deps --lock` with lib/nested unreadable"
# mutant: verify_partial cbt/deps/lock.cyr - "fail = fail + _deps_lock_unlisted;" => "" -> "W7 `cyrius deps --verify` with an unreadable directory the lock has no row under"
# mutant: clean_goes_on cbt/commands/clean.cyr cmd_clean "if (entries == 0) { return 1; }" => "if (entries == 0) { entries = vec_new(); }" -> "W8 `cyrius clean` with build/ unreadable"
# mutant: audit_goes_on programs/cyrius_type_audit.cyr _scan_dir "if (lr < 0) {" => "if (lr == 1) {" -> "W9 cyrius_type_audit with src/ unreadable"
# mutant: versions_none programs/cyriusly.cyr _cmd_list "if (dir_list_checked(str_from(versions_dir), entries) < 0) {" => "if (dir_list_checked(str_from(versions_dir), entries) == 1) {" -> "W10 cyriusly list with versions/ unreadable"
# mutant: smoke_root_opened cbt/commands/soak_smoke.cyr cmd_smoke "if (is_dir(str_from(sdir)) == 1) {" => "if (file_exists(sdir) == 1) {" -> "W11 `cyrius smoke` with tests/smcyr unreadable"
# mutant: soak_root_opened cbt/commands/soak_smoke.cyr _soak_harnesses "if (is_dir(str_from(sdir)) == 1) {" => "if (file_exists(sdir) == 1) {" -> "W12 `cyrius soak 1` with tests/scyr unreadable"
# mutant: vidya_partial programs/vidya.cyr vidya_load_dir "if (vec_len(unl) > 0) { return 0 - 1; }" => "" -> "W13 vidya_load_dir on an unreadable content directory"
# mutant: soak_absent cbt/commands/soak_smoke.cyr cmd_soak "if (is_dir(str_from(\"tests/tcyr\")) == 1) {" => "if (1 == 1) {" -> "A1 `cyrius soak 1` with no tests/ at all"
# mutant: lock_absent cbt/deps/lock.cyr _deps_lock_files "if (is_dir(str_from(dir)) == 0) { return out; }" => "" -> "A2 `cyrius deps --lock` with no lib/"
# mutant: audit_absent programs/cyrius_type_audit.cyr _scan_dir "if (is_dir(str_from(dir)) == 0) { return 0; }" => "" -> "A3 cyrius_type_audit with only src/"
# mutant: vidya_absent programs/vidya.cyr vidya_load_dir "if (is_dir(content_path) == 0) { return 0; }" => "" -> "A4 vidya_load_dir on a content path that does not exist"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
NAME=walkers_fail_closed_unreadable_dir
fails=0
checks=0
check() {
    checks=$((checks + 1))
    if [ "$2" = "$3" ]; then echo "  ok: $1"
    else echo "  FAIL: $1 — expected [$2], got [$3]"; fails=$((fails + 1)); fi
}
[ -x "$CC" ] || { echo "FAIL: $NAME — $CC not built"; exit 1; }
command -v timeout > /dev/null 2>&1 || { echo "FAIL: $NAME — needs timeout(1)"; exit 1; }
ulimit -c 0 2>/dev/null || :
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $NAME: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
# Restore every mode before removing — rm cannot descend a mode-000 directory.
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT

build_one() {   # $1 source (relative to ROOT), $2 dest
    ( cd "$ROOT" && "$CC" < "$1" > "$2" 2> "$T/build.err" ) || {
        echo "FAIL: $NAME — could not build $1"; sed -n '1,5p' "$T/build.err"; exit 1; }
    [ "$(wc -c < "$2")" -gt 20000 ] || { echo "FAIL: $NAME — $1 built to $(wc -c < "$2") bytes"; exit 1; }
    chmod +x "$2"
}
B="$T/bin"; mkdir -p "$B" "$T/hh" "$T/cyhome"
build_one cbt/cyrius.cyr "$B/cyrius"
build_one programs/cyrfmt.cyr "$B/cyrfmt"
build_one programs/cyrlint.cyr "$B/cyrlint"
build_one programs/cyrdoc.cyr "$B/cyrdoc"
build_one programs/cyrius_type_audit.cyr "$B/cyrius_type_audit"
build_one programs/cyriusly.cyr "$B/cyriusly"
cp "$CC" "$B/cycc"
cy() {   # $1 project dir, rest: the verb → $T/o, RC
    _d=$1; shift
    RC=0
    ( cd "$_d" && HOME="$T/hh" CYRIUS_HOME="$T/cyhome" CYRIUS_TEST_TIMEOUT=60 timeout 300 "$B/cyrius" "$@" ) > "$T/o" 2>&1 || RC=$?
}
has() { if grep -qF -- "$1" "$T/o"; then echo yes; else echo no; fi; }

P="$T/proj"; mkdir -p "$P/src/bad" "$P/tests/bad" "$P/fuzz/sub" "$P/benches/sub"
printf '[package]\nname = "wk"\nversion = "0.1.0"\n' > "$P/cyrius.cyml"
printf '# main\nfn main(): i64 {\n    return 0;\n}\n' > "$P/src/main.cyr"
printf '# bad\nfn bad_one( ):i64 {return 0;}   \n' > "$P/src/bad/x.cyr"
printf 'var r = 0;\nsyscall(60, r);\n' > "$P/tests/ok.tcyr"
printf 'var r = 1;\nsyscall(60, r);\n' > "$P/tests/bad/fails.tcyr"
printf 'var r = 1;\nsyscall(60, r);\n' > "$P/fuzz/sub/f.fcyr"
printf 'var r = 1;\nsyscall(60, r);\n' > "$P/benches/sub/b.bcyr"

# ── W0: the readable control — what the unreadable runs must never look like ────────────
cy "$P" test
check "W0 control: \`cyrius test\` over the readable tree says '1 passed, 1 failed', rc 1" "yes 1" "$(has '1 passed, 1 failed') $RC"
cy "$P" audit
check "W0 control: \`cyrius audit\` flags src/bad/x.cyr for formatting, rc non-zero" "yes yes" "$(has 'x.cyr') $([ "$RC" -ne 0 ] && echo yes || echo no)"

# ── Absent-root controls: run under every uid ──────────────────────────────────────────
K="$T/soakproj"; mkdir -p "$K/src"
printf '[package]\nname = "sk"\nversion = "0.1.0"\n' > "$K/cyrius.cyml"
# A "compiler" that writes its own executable to stdout: cycc(main) == main(main).
cat > "$K/src/main.cyr" <<'SELFCOPY'
var buf[8192];
var fd = syscall(2, "/proc/self/exe", 0, 0);
var n = syscall(0, fd, &buf, 65536);
while (n > 0) {
    syscall(1, 1, &buf, n);
    n = syscall(0, fd, &buf, 65536);
}
syscall(60, 0);
SELFCOPY
: > "$K/src/main_cx.cyr"   # a compiler's tree (`_is_compiler_tree`, 6.8.8)
cy "$K" soak 1
check "A1 \`cyrius soak 1\` with no tests/ at all: rc 0, '1/1 passed', no 'cannot list'" "0 yes no" "$RC $(has '1/1 passed') $(has 'cannot list')"

N="$T/nolibproj"; mkdir -p "$N/src"
printf '[package]\nname = "nl"\nversion = "0.1.0"\n' > "$N/cyrius.cyml"
printf 'fn main(): i64 {\n    return 0;\n}\n' > "$N/src/main.cyr"
cy "$N" deps --lock
check "A2 \`cyrius deps --lock\` with no lib/: rc 0, no 'cannot list'" "0 no" "$RC $(has 'cannot list')"
cy "$N" deps --verify
check "A2 \`cyrius deps --verify\` with no lib/: rc 0, no 'cannot list'" "0 no" "$RC $(has 'cannot list')"

RC=0; ( cd "$N" && timeout 60 "$B/cyrius_type_audit" --summary ) > "$T/o" 2>&1 || RC=$?
check "A3 cyrius_type_audit with only src/ (no lib/, programs/, src/backend/…): rc 0, no 'cannot list'" "0 no" "$RC $(has 'cannot list')"

cat > "$T/vp.cyr" <<'VPROBE'
include "lib/string.cyr"
include "lib/alloc.cyr"
include "lib/fmt.cyr"
include "lib/vec.cyr"
include "lib/str.cyr"
include "lib/syscalls.cyr"
include "lib/hashmap.cyr"
include "lib/io.cyr"
include "lib/fs.cyr"
include "lib/tagged.cyr"
include "lib/bayan.cyr"
include "programs/vidya.cyr"
var vr = vidya_registry_new();
sys_write(STDOUT_FD, "absent=", 7);
fmt_int(vidya_load_dir(vr, str_from("vabsent")));
sys_write(STDOUT_FD, " unread=", 8);
fmt_int(vidya_load_dir(vr, str_from("vunread")));
sys_write(STDOUT_FD, "\n", 1);
syscall(60, 0);
VPROBE
( cd "$ROOT" && "$CC" < "$T/vp.cyr" > "$B/vprobe" 2> "$T/build.err" ) || {
    echo "FAIL: $NAME — could not build the vidya probe"; sed -n '1,5p' "$T/build.err"; exit 1; }
chmod +x "$B/vprobe"
V="$T/vidyaproj"; mkdir -p "$V/vunread/topic"
RC=0; ( cd "$V" && timeout 60 "$B/vprobe" ) > "$T/o" 2>&1 || RC=$?
check "A4 vidya_load_dir on a content path that does not exist: 0 entries, not -1" "0 yes" "$RC $(has 'absent=0 ')"

if [ "$(id -u)" = "0" ]; then
    echo "  SKIP: W1-W13 — running as root (uid 0 reads a mode-000 directory)"
    GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
else
    chmod 000 "$P/tests/bad" "$P/src/bad" "$P/fuzz/sub" "$P/benches/sub"

    cy "$P" test
    check "W1 \`cyrius test\` with tests/bad unreadable: rc 1" 1 "$RC"
    check "   …names it" yes "$(has 'cannot list directory: tests/bad')"
    check "   …and never '1 passed, 0 failed'" no "$(has '1 passed, 0 failed')"

    cy "$P" test tests
    check "W2 \`cyrius test tests\` (directory form): rc 1, tests/bad named" "1 yes" "$RC $(has 'cannot list directory: tests/bad')"

    cy "$P" audit
    check "W3 \`cyrius audit\` with src/bad unreadable: rc non-zero" yes "$([ "$RC" -ne 0 ] && [ "$RC" -ne 124 ] && echo yes || echo no)"
    check "   …names src/bad as a directory it could not list" yes "$(has 'src/bad: cannot list directory')"
    check "   …and never 'ok: format clean'" no "$(has 'ok: format clean')"
    check "   …and never 'ok: lint clean'" no "$(has 'ok: lint clean')"

    cy "$P" fuzz
    check "W4 \`cyrius fuzz\` with fuzz/sub unreadable: rc 1, named" "1 yes" "$RC $(has 'cannot list directory: fuzz/sub')"

    cy "$P" bench benches
    check "W5 \`cyrius bench benches\` with benches/sub unreadable: rc 1, named" "1 yes" "$RC $(has 'cannot list directory: benches/sub')"

    chmod 755 "$P/tests/bad" "$P/src/bad" "$P/fuzz/sub" "$P/benches/sub"

    # ── W6/W7: the lock — an integrity check must not pass over files it cannot see ─────
    L="$T/lockproj"; mkdir -p "$L/lib/nested"
    printf '[package]\nname = "lk"\nversion = "0.1.0"\n' > "$L/cyrius.cyml"
    printf 'fn a(): i64 { return 1; }\n' > "$L/lib/m1.cyr"
    printf 'fn c(): i64 { return 3; }\n' > "$L/lib/nested/m3.cyr"
    chmod 000 "$L/lib/nested"
    cy "$L" deps --lock
    check "W6 \`cyrius deps --lock\` with lib/nested unreadable: rc non-zero" yes "$([ "$RC" -ne 0 ] && echo yes || echo no)"
    check "   …names lib/nested" yes "$(has 'cannot list directory: lib/nested')"
    check "   …and writes no cyrius.lock" no "$([ -e "$L/cyrius.lock" ] && echo yes || echo no)"
    chmod 755 "$L/lib/nested"
    cy "$L" deps --lock
    check "W7 premise: the readable tree locks (rc 0)" 0 "$RC"
    chmod 000 "$L/lib/nested"
    cy "$L" deps --verify
    chmod 755 "$L/lib/nested"
    check "W7 \`cyrius deps --verify\` with lib/nested unreadable: rc 1, named" "1 yes" "$RC $(has 'cannot list directory: lib/nested')"

    # 6.7.22: lib/nested's m3.cyr has a lock row, so the row above fails for a file it cannot open too. Here
    # the one file under the unreadable directory has none: only the directory itself can fail the verify.
    mkdir -p "$L/lib/later"; printf 'fn d(): i64 { return 4; }\n' > "$L/lib/later/m4.cyr"
    chmod 000 "$L/lib/later"
    cy "$L" deps --verify
    chmod 755 "$L/lib/later"
    check "W7 \`cyrius deps --verify\` with an unreadable directory the lock has no row under: rc 1, named" "1 yes" "$RC $(has 'cannot list directory: lib/later')"

    # ── W8: cyrius clean ─────────────────────────────────────────────────────────────────
    C="$T/cleanproj"; mkdir -p "$C/build"; : > "$C/build/junk"
    printf '[package]\nname = "cl"\nversion = "0.1.0"\n' > "$C/cyrius.cyml"
    chmod 000 "$C/build"
    cy "$C" clean
    chmod 755 "$C/build"
    check "W8 \`cyrius clean\` with build/ unreadable: rc 1, named (not 'removed 0 files')" "1 yes no" "$RC $(has 'cannot list directory: build') $(has 'removed 0')"

    # ── W9: cyrius_type_audit ────────────────────────────────────────────────────────────
    A="$T/auditproj"; mkdir -p "$A/src" "$A/lib"
    printf 'fn pub_one(x) { return x; }\n' > "$A/src/m.cyr"
    chmod 000 "$A/src"
    RC=0; ( cd "$A" && timeout 60 "$B/cyrius_type_audit" --summary ) > "$T/o" 2>&1 || RC=$?
    chmod 755 "$A/src"
    check "W9 cyrius_type_audit with src/ unreadable: rc 1, named" "1 yes" "$RC $(has 'cannot list directory: src')"

    # ── W10: cyriusly list ───────────────────────────────────────────────────────────────
    H="$T/lhome"; mkdir -p "$H/versions/9.9.9"
    chmod 000 "$H/versions"
    RC=0; ( HOME="$T/hh" CYRIUS_HOME="$H" timeout 60 "$B/cyriusly" list ) > "$T/o" 2>&1 || RC=$?
    chmod 755 "$H/versions"
    check "W10 cyriusly list with versions/ unreadable: rc 1, named, not '(none …)'" "1 yes no" "$RC $(has 'cannot list') $(has '(none')"

    # ── W11/W12: an unreadable harness ROOT (not just a subdirectory) ───────────────────
    # The guard in front of each walk was file_exists — an open(), which fails on a mode-000
    # directory — so the root was skipped as if absent and the walker never ran.
    M="$T/smokeproj"; mkdir -p "$M/src" "$M/tests/smcyr"
    printf '[package]\nname = "sm"\nversion = "0.1.0"\n' > "$M/cyrius.cyml"
    printf 'var r = 1;\nsyscall(60, r);\n' > "$M/tests/smcyr/s.smcyr"
    chmod 000 "$M/tests/smcyr"
    cy "$M" smoke
    chmod 755 "$M/tests/smcyr"
    # 'smoke harnesses found' matches the empty-corpus line both before and after 6.7.9 reworded it.
    check "W11 \`cyrius smoke\` with tests/smcyr unreadable: rc 1, named, never the empty-corpus line" "1 yes no" "$RC $(has 'cannot list directory: tests/smcyr') $(has 'smoke harnesses found')"

    mkdir -p "$K/tests/scyr"
    printf 'var r = 0;\nsyscall(60, r);\n' > "$K/tests/scyr/h.scyr"
    chmod 000 "$K/tests/scyr"
    cy "$K" soak 1
    chmod 755 "$K/tests/scyr"
    check "W12 \`cyrius soak 1\` with tests/scyr unreadable: rc 1, named" "1 yes" "$RC $(has 'cannot list directory: tests/scyr')"

    chmod 000 "$V/vunread"
    RC=0; ( cd "$V" && timeout 60 "$B/vprobe" ) > "$T/o" 2> "$T/e" || RC=$?
    chmod 755 "$V/vunread"
    check "W13 vidya_load_dir on an unreadable content directory: -1, named" "yes yes" "$(has 'unread=-1') $(grep -qF 'vidya: cannot list directory: vunread' "$T/e" && echo yes || echo no)"
fi

echo ""
if [ "$fails" -gt 0 ]; then
    echo "FAIL: $NAME — $fails of $checks checks failed"
    exit 1
fi
# 6.6.11 (K1): an axis that could not run makes the gate a SKIP (77), never a PASS.
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: walkers_fail_closed_unreadable_dir — $GATE_SKIPS axis/leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: $NAME — $checks checks"
exit 0
