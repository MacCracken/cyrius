#!/bin/sh
# cli_progress_line_not_spliced.sh — v6.6.6 (bite 24d; widened by bite 24's review).
#
# A NAMED error never lands INSIDE an open CLI progress header, and the success result
# still lands ON it.
#
# ⚠ RENAMED from `build_progress_line_not_spliced.sh` at the bite 24 review. The property
# was never build-specific; the gate only measured `cyrius build` because that is where
# the defect was reported, and the review then found the same open-header shape unfixed in
# `_fuzz_run_one` and in cmd_soak's / cmd_smoke's walkers. A gate whose name is narrower
# than its claim invites exactly that gap, so the name moved with the claim.
#
# ⛔ WHAT IT DID BEFORE. `cmd_build` writes an unterminated header — `compile a.cyr -> out
# [x86_64] `, `emit-js t.ts -> out.js [js] `, `emit-cx a.cyr -> out.cyx [cx] ` — so that
# `OK` finishes the line. Every verb was then CALLED with that line open, so each one's own
# named diagnostic was spliced into it. Measured at 55d7819 / 0bcdbbc1:
#   emit-cx a.cyr -> out.cyx [cx] error: cycc not found — cannot build the cx compiler
#   FAIL
#   compile a.cyr -> bin.d [x86_64] error: could not rename the temp output onto: bin.d
#   FAILED (compiler exit 1)
# and on aarch64, bite 23b's five-line refusal opened mid-header. The information is all
# there, which is why it survived — but it reads as one corrupted line, and the `FAIL`
# that follows looks like part of the error rather than the verdict.
#
# ⛔ AND WHAT THE FIRST FIX MISSED (bite 24 review). Three more callers leave a header open
# across `compile()` — `_fuzz_run_one` and the `.scyr` / `.smcyr` walkers in cmd_soak /
# cmd_smoke — and two of them are LIVE, not latent:
#   $ CYRIUS_HOME=<empty> cyrius fuzz h.fcyr
#     h.fcyr                    error: cycc not found. Install Cyrius or set CYRIUS_HOME.
#   COMPILE FAIL
# Axes 6-9 cover them: two runtime, one structural (for the `.scyr` walker, which no cheap
# runtime axis reaches), and a positive control of their own.
#
# ⛔ AND THE ERRORS THAT NEVER WENT THROUGH `_err` AT ALL (bite 24 review). `_cbt_tmpdir`
# prints its two FAIL-CLOSED diagnostics directly — multi-line, on stdout, which is where
# the open line is — so `_progress_close()` was never called for them, and `compile()`
# reaches that fn through `_materialize_source` with the header open. Reachable on POSIX,
# not just on PE:
#   compile src/a.cyr -> out.bin [x86_64] error: cannot create a private temp directory
#   under /tmp (fail-closed)
# Axes 10 (runtime, in a private mount+PID namespace) and 11 (structural, for the PE-only
# branch and for hosts without namespaces) cover those.
#
# ⭐ THIS GATE PINS THE PROPERTY, NOT THE MECHANISM. Either remedy is correct: don't open
# the line until the verb is going to run, or close it before the error. (The 6.6.6 fix
# uses both — a pre-flight check for `--target=js` / `--target=cx`, and a `_progress_open`
# flag that `_err`/`_err_ctx` close, which is the only option for errors raised from inside
# `compile()`.) A gate that pinned one of them would pass while the other was broken.
#
# ⭐ THE POSITIVE CONTROL IS THE LOAD-BEARING AXIS. "Always newline after the header" makes
# every negative axis green and throws away the v6.5.50 design in which the result lands on
# the header line — so `OK` and `OK (N bytes)` must still be on the SAME physical line as
# `compile `/`emit-js ` in the same run.
#
# ⚠ ANTI-VACUOUS: each negative axis requires the error to be PRESENT as well as unspliced.
# Otherwise a build that printed nothing at all would pass every one of them.
#
# MUTATION LEDGER (measured; each mutant a `git archive HEAD` copy with cbt/ overlaid, the
# CLIs rebuilt from it, gate re-run against it)
#   M1. the whole bite reverted (both pre-flight checks and `_progress_open` removed)
#       -> RED: axes 1, 2, 3, 4 — every named error back inside its header
#   M2. only the two pre-flight checks removed (the `_progress_open` flag kept)
#       -> GREEN, DELIBERATELY. The flag alone is the OTHER valid remedy: the header is
#          printed and then closed before the refusal. The output is uglier (a dangling
#          `emit-js t.ts -> neg.js [js]` line for a verb that never ran) but the defect —
#          a diagnostic INSIDE the header — is gone. A gate that reddened here would be
#          pinning the mechanism, which is the thing this gate deliberately does not do.
#   M3. only `_progress_close()` neutered (the pre-flight checks kept)
#       -> RED: axes 3 and 4, the errors raised INSIDE `compile()`, which no pre-flight
#          check can cover, and (since 6.7.15) axis 1, whose error is raised inside
#          `_emit_js`. Axis 2 stays GREEN.
#   M4. a bare newline written after each header (the naive "always newline" fix)
#       -> RED: the POSITIVE CONTROL alone. Every negative axis stays GREEN, which is
#          exactly why axis 5 is in the same run.
#          ⚠ The gate's own first M4 made `_progress_close()` unconditional and PASSED —
#          that fn is only ever CALLED from `_err`/`_err_ctx`, so it changes nothing on a
#          successful build. The mutant has to be the naive fix at the WRITE site.
#   Real tree -> GREEN.
#
# MUTATION LEDGER for the bite-24-review widening (axes 6-9; same method, a mutant root
# staged with `git archive HEAD cbt lib src VERSION` plus the working cbt/ overlaid)
#   N1. all three walker `_progress_open` markers neutered
#       -> RED: axes 6, 7 and 8.
#   N2. ONLY cmd_soak's `.scyr` marker neutered
#       -> RED: axis 8 ALONE. This is the mutant axis 8 exists for — that walker sits past
#          a full self-host loop, so no runtime axis in this gate can reach it.
#   N3. a bare newline written after `_fuzz_run_one`'s padding (the naive unsplice)
#       -> RED: axis 9 ALONE, the walkers' positive control. Axes 6, 7 and 8 stay GREEN,
#          which is the same trap axis 5 exists for on the build side.
#   N4. the fuzz marker demoted to a COMMENT
#       -> RED: axes 6 and 8. Axis 8 reds only because it strips comments from the window;
#          without that it would read the comment as the fix.
#   P1. both `_progress_close()` calls removed from `_cbt_tmpdir`
#       -> RED: axes 10 and 11.
#   P2. ONLY the PE-only branch's close removed (%TEMP% and %TMP% both unset)
#       -> RED: axis 11 ALONE. That branch cannot be reached from POSIX at all, which is
#          why the structural axis exists alongside the namespace one.
#   P3. the reachable close demoted to a COMMENT
#       -> RED: axes 10 and 11 (axis 11 strips comments too).
#   Real tree -> GREEN.
#
# ⛔ AND THE COMPILER CHILD'S OWN STDERR (6.6.18, poison-10). `_progress_open` closes the
# line for cbt's NAMED errors only; cycc's stderr was inherited, so its notes still landed
# between the padded path and the verdict — on every harness with a dead fn:
#   h.fcyr                    note: 1 unreachable fns (48 bytes — set CYRIUS_DCE=1 ...)
#   PASS
# `_fuzz_run_one` now captures the child's stderr (`_cc_stderr_to`) and relays it after the
# verdict. Axis 12 pins it: verdict ON the header, no header line carrying `note:`, and the
# note still printed (anti-vacuous — dropping the capture's relay would pass the rest).
#   Q1. the capture removed (pre-6.6.18 shape)          -> RED: axis 12 (spliced)
#   Q2. capture kept, relay call removed                -> RED: axis 12 (note lost)
#   Real tree -> GREEN.
#
# 6.8.2 — AND THE RUN. fuzz, smoke and soak marked the row open across compile() alone, so an error cbt names
# about RUNNING the harness (no qemu for a cross target, a program that will not start) landed in the column.
# Axis 13: a compiler that writes no program, so the harness compiles and does not start. `fuzz --poison=ab` captures its
# two runs: said by the child, the error went into the column and the line meant to close it into the capture. The
# parent says it, once per run, and the two runs share the row: one line closes it, and none is empty between them.
# mutant: run_row_unmarked cbt/build.cyr _run_in_row "    _progress_open = 1;\n" => "" -> "axis13 fuzz h.fcyr"
# mutant: said_by_the_child cbt/build.cyr _exec_failed "store64(_exec_note, 0 - rc);" => "_exec_say(0 - rc);" -> "axis13 fuzz --poison=ab h.fcyr"
# mutant: ab_row_unmarked cbt/commands/fuzz.cyr _fuzz_ab_finish "    _progress_open = 1;\n    var ea" => "    var ea" -> "axis13 fuzz --poison=ab h.fcyr"
# Axis 14: the same for a COMPILER that will not start: build's three headers, fuzz's row, and soak's `[N/M] `, which was
# not marked open across the self-host steps nor while its tests are listed.
# mutant: soak_step_unmarked cbt/commands/soak_smoke.cyr cmd_soak "        _progress_open = 1;     # the `[N/M] ` header: what a step names itself starts a line of its own\n" => "" -> "axis14 soak 1"
# mutant: soak_list_unmarked cbt/commands/soak_smoke.cyr cmd_soak "                _progress_open = 1;\n                tent = " => "                tent = " -> "axis14 soak 1 (tests/tcyr unreadable)"
# mutant: ab_row_twice cbt/commands/fuzz.cyr _fuzz_ab_finish "    var eb = " => "    _progress_open = 1;\n    var eb = " -> "axis13 fuzz --poison=ab h.fcyr: the two runs"
#
# ⚠ qemu-aarch64 is an EMULATOR, not hardware; it is only used to run the aarch64 CLI's
# --target=js arm, a CLI-side path. Axes 2-5 are native.
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: cli_progress_line_not_spliced: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL cli_progress_line_not_spliced: no compiler at $CC"; exit 1; }
fail=0

cat cbt/cyrius.cyr | "$CC" > "$D/cli" 2>"$D/cli.err" || true
if [ ! -s "$D/cli" ]; then
  echo "FAIL: could not build the CLI from cbt/cyrius.cyr"; sed 's/^/    /' "$D/cli.err"
  echo "FAIL cli_progress_line_not_spliced"; exit 1
fi
chmod +x "$D/cli"
# The CLI has no cycc beside it, so it takes the home's (find_tools, cbt/core.cyr): a throwaway home
# holding the compiler under test, never the caller's.
mkdir -p "$D/home/bin"
cp "$CC" "$D/home/bin/cycc" && chmod +x "$D/home/bin/cycc"
CYRIUS_HOME="$D/home"; export CYRIUS_HOME

W="$D/w"; mkdir -p "$W" "$D/emptyhome"
printf 'fn main(): i64 { return 0; }\n' > "$W/a.cyr"
printf 'export const x: number = 1;\nexport function f(a: number): number { return a + 1; }\n' > "$W/t.ts"
# The two PADDED-COLUMN walkers (bite 24 review). Their header is `  <path><padding>` with
# no verb, so they get their own splice check keyed on the path itself.
mkdir -p "$W/smoke"
printf 'fn main(): i64 { return 0; }\n' > "$W/h.fcyr"
printf 'fn main(): i64 { return 0; }\n' > "$W/smoke/probe.smcyr"

# A spliced line is one that BEGINS with a progress header and also carries an `error:`.
# The header verbs are read off cmd_build rather than typed here, so a renamed verb makes
# this vacuous-loud instead of silently unchecked. (6.7.20: cbt writes a literal through `_ow`,
# which measures it — CHANGELOG [6.7.20].)
VERBS=$(sed -n 's/^[ \t]*_ow("\(compile\|emit-js\|emit-cx\) ");.*/\1/p' cbt/commands/build_run.cyr | sort -u | tr '\n' '|' | sed 's/|$//')
if [ -z "$VERBS" ] || [ "$(printf '%s' "$VERBS" | tr '|' '\n' | grep -c .)" -lt 3 ]; then
  echo "FAIL: could not derive the three progress verbs from cbt/commands/build_run.cyr (got '$VERBS')"
  echo "FAIL cli_progress_line_not_spliced"; exit 1
fi

check_unspliced() {   # $1 = label, $2 = output file
  lab=$1; f=$2
  if ! grep -q 'error:' "$f"; then
    echo "FAIL $lab: no 'error:' in the output at all — the axis is vacuous, not passing"
    sed 's/^/    /' "$f"; return 1
  fi
  sp=$(grep -nE "^($VERBS) .*error:" "$f" || true)
  if [ -n "$sp" ]; then
    echo "FAIL $lab: a named error is spliced INTO the progress header:"
    printf '%s\n' "$sp" | sed 's/^/    /'
    return 1
  fi
  return 0
}

# The padded-column walkers (`cyrius fuzz`, `cyrius smoke`) write `  <path><padding>` and
# leave it open for `PASS` / `FAIL`, so their splice shows up as the PATH and an `error:`
# on one line. Same anti-vacuous rule: the error must also be present.
check_unspliced_pad() {   # $1 = label, $2 = output file, $3 = the path in the header
  lab=$1; f=$2; nd=$3
  if ! grep -q 'error:' "$f"; then
    echo "FAIL $lab: no 'error:' in the output at all — the axis is vacuous, not passing"
    sed 's/^/    /' "$f"; return 1
  fi
  sp=$(grep -n "$nd.*error:" "$f" || true)
  if [ -n "$sp" ]; then
    echo "FAIL $lab: a named error is spliced INTO the padded progress header:"
    printf '%s\n' "$sp" | sed 's/^/    /'
    return 1
  fi
  return 0
}

# ── axis 1 — the aarch64 --target=js arm's named failure ─────────────────────────────
# Until 6.7.15 this was bite 23b's refusal (the aarch64 compiler had no --emit-js). Every host
# fork has it since 6.7.15 (D38), so the arm now runs, and its named failure is the compiler
# it cannot find: a throwaway CYRIUS_HOME and a cwd outside the repo leave none, and
# `_emit_js` names that with the header open. Never the user's ~/.cyrius.
if command -v qemu-aarch64 >/dev/null 2>&1; then
  cat src/main_aarch64.cyr | "$CC" > "$D/cc_a64" 2>"$D/cc_a64.err"
  if [ ! -s "$D/cc_a64" ]; then
    echo "FAIL axis1: could not build the aarch64-emitting cross compiler"; sed 's/^/    /' "$D/cc_a64.err"; fail=1
  else
    chmod +x "$D/cc_a64"
    cat cbt/cyrius.cyr | "$D/cc_a64" > "$D/cli_a64" 2>"$D/cli_a64.err" || true
    if [ ! -s "$D/cli_a64" ]; then
      echo "FAIL axis1: could not build the aarch64 CLI"; sed 's/^/    /' "$D/cli_a64.err"; fail=1
    else
      chmod +x "$D/cli_a64"
      ( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/emptyhome" qemu-aarch64 "$D/cli_a64" build --target=js t.ts neg.js >"$D/a1.out" 2>&1 < /dev/null ) || true
      check_unspliced axis1 "$D/a1.out" || fail=1
    fi
  fi
else
  echo "  SKIP axis 1 — qemu-aarch64 not installed (the aarch64 --target=js arm's named failure)."
  GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

# ── axis 2 — the cx arm's own named failure ──────────────────────────────────────────
# A throwaway CYRIUS_HOME with no tools dir makes `_ensure_cc_cx` fail by name. Nothing
# under the real ~/.cyrius is read or written.
( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/emptyhome" "$D/cli" build --target=cx a.cyr out.cyx >"$D/a2.out" 2>&1 ) || true
check_unspliced axis2 "$D/a2.out" || fail=1

# ── axis 3 — an error raised INSIDE compile(): the rename that cannot happen ──────────
rm -rf "$W/bin.d"; mkdir -p "$W/bin.d"
( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli" build a.cyr bin.d >"$D/a3.out" 2>&1 ) || true
check_unspliced axis3 "$D/a3.out" || fail=1

# ── axis 4 — a second error raised inside compile(): a missing output directory ───────
( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli" build a.cyr "$D/absent/deeper/out" >"$D/a4.out" 2>&1 ) || true
check_unspliced axis4 "$D/a4.out" || fail=1

# ── axis 5 — POSITIVE CONTROL: the result still lands ON the header line ─────────────
rc=0; ( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli" build a.cyr ok.bin >"$D/a5n.out" 2>&1 ) || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL axis5 (positive control): a normal native build exited $rc"
  sed 's/^/    /' "$D/a5n.out"; fail=1
elif ! grep -qE '^compile .* OK( \([0-9]+ bytes\))?$' "$D/a5n.out"; then
  echo "FAIL axis5 (positive control): the result is no longer on the header line — the"
  echo "            v6.5.50 single-line build report was thrown away to unsplice the errors"
  sed 's/^/    /' "$D/a5n.out"; fail=1
fi
rc=0; ( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli" build --target=js t.ts ok.js >"$D/a5j.out" 2>&1 ) || rc=$?
if [ "$rc" -ne 0 ] || [ ! -s "$W/ok.js" ]; then
  echo "FAIL axis5 (positive control): a normal --target=js build exited $rc / produced no JS"
  sed 's/^/    /' "$D/a5j.out"; fail=1
elif ! grep -qE '^emit-js .* OK$' "$D/a5j.out"; then
  echo "FAIL axis5 (positive control): the emit-js result is no longer on the header line"
  sed 's/^/    /' "$D/a5j.out"; fail=1
fi

# ── axis 6 — `cyrius fuzz`: the padded walker header (bite 24 review) ────────────────
# Live, not latent: the destination is always the private temp dir, but `current_cc()`
# answering 0 is a NAMED compile() error and it spliced straight into the column.
( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/emptyhome" "$D/cli" fuzz h.fcyr >"$D/a6.out" 2>&1 ) || true
check_unspliced_pad axis6 "$D/a6.out" "h\.fcyr" || fail=1

# ── axis 7 — `cyrius smoke`: the same walker shape, a second command ─────────────────
( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/emptyhome" "$D/cli" smoke >"$D/a7.out" 2>&1 ) || true
check_unspliced_pad axis7 "$D/a7.out" "probe\.smcyr" || fail=1

# ── axis 8 — STRUCTURAL: every padded header that then compiles marks the line open ──
# cmd_soak's `.scyr` walker is the third site and no cheap runtime axis reaches it (it
# sits past a full self-host loop), so the property is also asserted over the SOURCE.
# The sites are DERIVED from the padding loop — not a list of function names — so a
# fourth walker written tomorrow is covered the day it is written. Two floors keep it
# from going quietly vacuous: the total, and how many of those headers compile.
pad_total=0; pad_with_compile=0; pad_bad=""
for f in $(find cbt -name '*.cyr' | LC_ALL=C sort); do
  for ln in $(grep -n 'while ([a-z_]*pad > 0) { _ow(" ")' "$f" | cut -d: -f1); do
    pad_total=$((pad_total + 1))
    # COMMENTS STRIPPED FIRST, both ways round: a comment that happens to mention
    # `compile(` truncated the window early (which is how this axis first reported a
    # false positive), and a comment that mentions `_progress_open = 1` would otherwise
    # satisfy it without any code doing so.
    win=$(sed -n "$((ln + 1)),$((ln + 16))p" "$f" | grep -v '^[ 	]*#')
    case "$win" in *"compile("*) ;; *) continue ;; esac
    pad_with_compile=$((pad_with_compile + 1))
    pre=$(printf '%s\n' "$win" | sed -n '1,/compile(/p')
    case "$pre" in
      *"_progress_open = 1"*) ;;
      *) pad_bad="$pad_bad $f:$ln" ;;
    esac
  done
done
if [ "$pad_total" -lt 4 ] || [ "$pad_with_compile" -lt 3 ]; then
  echo "FAIL axis8: derived $pad_total padded progress headers in cbt/ ($pad_with_compile of them"
  echo "            compiling) — below the floor, so this axis is measuring nothing. Either the"
  echo "            padding idiom changed or the walkers moved; re-derive before lowering it."
  fail=1
fi
if [ -n "$pad_bad" ]; then
  echo "FAIL axis8: a padded progress header is left OPEN across compile() without setting"
  echo "            _progress_open, so that compile()'s named errors splice into it:"
  for b in $pad_bad; do echo "    $b"; done
  fail=1
fi

# ── axis 9 — POSITIVE CONTROL for the walkers: PASS still lands ON the padded line ───
# Same load-bearing role as axis 5: a bare newline after the padding unsplices every
# negative axis and throws the aligned PASS/FAIL column away.
rc=0; ( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli" fuzz h.fcyr >"$D/a9.out" 2>&1 ) || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL axis9 (positive control): a normal fuzz run exited $rc"
  sed 's/^/    /' "$D/a9.out"; fail=1
elif ! grep -qE '^  h\.fcyr  +PASS$' "$D/a9.out"; then
  echo "FAIL axis9 (positive control): the walker result is no longer on the header line —"
  echo "            the aligned PASS/FAIL column was thrown away to unsplice the errors"
  sed 's/^/    /' "$D/a9.out"; fail=1
fi

# ── axis 10 — the fail-closed temp-directory diagnostic (bite 24 review) ─────────────
# `_cbt_tmpdir` prints its two fail-closed messages DIRECTLY (multi-line, on stdout —
# where the open line is), so they never went through `_err`/`_err_ctx` and bite 24d's
# remedy did not reach them. `compile()` reaches `_cbt_tmpdir` via `_materialize_source`
# while the header is open, so this spliced too. REACHABLE on POSIX, not only on PE:
# 16 taken candidates is all it takes.
#
# The run is fully isolated — a private mount namespace with a fresh tmpfs over /tmp and
# a private PID namespace, so the candidate names are ours, the real /tmp is untouched
# (another lane's `cyrius-*` dirs are neither read nor created), and nothing survives the
# namespace. The CLI and the compiler are handed in on fds 3 and 4 because $D, and a $CYCC, may
# live under the /tmp we mask.
# ⚠ The source must be in a SUBDIRECTORY: `_materialize_source` only needs a temp file
# when it has something to prepend, and `src/` earns the `#@incdir` marker (v6.5.7).
if unshare -rm true >/dev/null 2>&1 && unshare -rpf --mount-proc true >/dev/null 2>&1; then
  exec 3<"$D/cli" 4<"$CC"
  unshare -rmpf --mount-proc sh -c '
    mount -t tmpfs none /tmp || exit 9
    # This axis squeezes the candidates under /tmp, so the CLI must use /tmp: an absolute
    # $TMPDIR is honoured since 6.6.9 and would route it (and mktemp) around the squeeze.
    unset TMPDIR
    # The workspace comes from mktemp even here. The tmpfs is private and dies with the
    # namespace, so a fixed name would be harmless — but naming one would be indefensible
    # to a reader (and to tests/gates/toolchain/gates_never_write_tree.sh axis 5, which
    # cannot see that this /tmp is not the shared one).
    NSW=$(mktemp -d) && [ -d "$NSW" ] || { echo "FAIL: axis10: mktemp -d inside the namespace"; exit 9; }
    mkdir -p "$NSW/src" "$NSW/build" || exit 9
    cat <&3 > "$NSW/cyrius" && chmod +x "$NSW/cyrius" || exit 9
    cat <&4 > "$NSW/build/cycc" && chmod +x "$NSW/build/cycc" || exit 9
    printf "fn main(): i64 { return 0; }\n" > "$NSW/src/a.cyr"
    # Occupy every one of the 16 candidates for every plausible in-namespace PID, in ONE
    # mkdir so the fork count stays small and the CLI lands well inside the window.
    ARGS=""; p=2
    while [ $p -le 250 ]; do
      ARGS="$ARGS /tmp/cyrius-$p"
      j=1; while [ $j -le 15 ]; do ARGS="$ARGS /tmp/cyrius-$p-$j"; j=$((j+1)); done
      p=$((p+1))
    done
    mkdir -p $ARGS || exit 9
    cd "$NSW" || exit 9
    ulimit -c 0
    CYRIUS_RESOLVED=1 ./cyrius build src/a.cyr out.bin 2>&1
  ' >"$D/a10.out" 2>&1 || true
  exec 3<&- 4<&-
  if ! grep -q 'cannot create a private temp directory' "$D/a10.out"; then
    echo "FAIL axis10: the fail-closed temp-directory path was never reached — the axis is"
    echo "            vacuous, not passing. Either the PID window (2-250) missed the CLI or"
    echo "            _materialize_source no longer needs a temp file for a src/ entry."
    sed 's/^/    /' "$D/a10.out"; fail=1
  else
    sp=$(grep -nE "^($VERBS) .*(error:|cannot create)" "$D/a10.out" || true)
    if [ -n "$sp" ]; then
      echo "FAIL axis10: the fail-closed temp-directory diagnostic is spliced INTO the header:"
      printf '%s\n' "$sp" | sed 's/^/    /'
      fail=1
    fi
  fi
else
  echo "  SKIP axis 10 — unprivileged user/PID namespaces unavailable (the fail-closed"
  GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
  echo "       temp-directory diagnostic; axis 11 still asserts it structurally)."
fi

# ── axis 11 — STRUCTURAL: every fail-closed exit in `_cbt_tmpdir` closes the line ────
# The PE-only branch (%TEMP% and %TMP% both unset) has no runtime axis here at all, and
# axis 10 SKIPs where namespaces are unavailable, so the property is also asserted over
# the source. Derived from the function body with a floor, not from a list of messages.
tdbody=$(awk '/^fn _cbt_tmpdir\(\)/{f=1} f{print} f&&/^}/{exit}' cbt/build.cyr | grep -v '^[ 	]*#')
tdexits=$(printf '%s\n' "$tdbody" | grep -c 'sys_exit(')
if [ "$tdexits" -lt 2 ]; then
  echo "FAIL axis11: found $tdexits fail-closed exits in _cbt_tmpdir (expected at least 2) —"
  echo "             the axis is measuring nothing; re-derive before lowering the floor."
  fail=1
else
  tdclose=$(printf '%s\n' "$tdbody" | awk '
    /_progress_close\(\)/ { seen = 1 }
    /sys_exit\(/ { if (seen) { ok++ } ; seen = 0 }
    END { print ok + 0 }')
  if [ "$tdclose" -ne "$tdexits" ]; then
    echo "FAIL axis11: $tdclose of $tdexits fail-closed exits in _cbt_tmpdir close the progress"
    echo "             line first. That fn prints its diagnostics DIRECTLY (stdout, multi-line),"
    echo "             so _err/_err_ctx's _progress_close() never runs for them."
    fail=1
  fi
fi

# ── axis 12 — the compiler CHILD's stderr is relayed AFTER the fuzz verdict (6.6.18) ──
# A harness with a dead fn makes cycc print `note: 1 unreachable fns (...)` on stderr.
printf 'fn _q12_dead(): i64 { return 1; }\nfn main(): i64 { return 0; }\n' > "$W/n.fcyr"
rc=0; ( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli" fuzz n.fcyr >"$D/a12.out" 2>&1 ) || rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL axis12: a fuzz run of a harness with a dead fn exited $rc"
  sed 's/^/    /' "$D/a12.out"; fail=1
elif grep -q 'n\.fcyr.*note:' "$D/a12.out"; then
  echo "FAIL axis12: the compiler's note is spliced INTO the padded progress header:"
  grep -n 'n\.fcyr.*note:' "$D/a12.out" | sed 's/^/    /'; fail=1
elif ! grep -qE '^  n\.fcyr  +PASS$' "$D/a12.out"; then
  echo "FAIL axis12: PASS is no longer on the padded header line"
  sed 's/^/    /' "$D/a12.out"; fail=1
elif ! grep -q '^note: .*1 unreachable fns' "$D/a12.out"; then
  echo "FAIL axis12: the compiler's note was not relayed at all — the capture swallowed it"
  sed 's/^/    /' "$D/a12.out"; fail=1
fi

# ── axis 13 — an error about RUNNING the harness closes the row first (6.8.2) ──
# The stand-in compiler writes itself, so soak's self-host check passes, and for a source that says NOSTART a file
# no host can start.
mkdir -p "$D/nshome/bin" "$D/ns/src" "$D/ns/tests/tcyr" "$D/ns/smoke"
cat > "$D/nshome/bin/cycc" <<'STUB'
#!/bin/sh
case "$(cat)" in *NOSTART*) echo "no program" ;; *) cat "$0" ;; esac
STUB
chmod +x "$D/nshome/bin/cycc"
echo '# a compiler' > "$D/ns/src/main.cyr"
: > "$D/ns/src/main_cx.cyr"   # a compiler's tree (`_is_compiler_tree`, 6.8.8)
for f in h.fcyr smoke/probe.smcyr tests/tcyr/t.tcyr; do echo '# NOSTART' > "$D/ns/$f"; done
for v in "fuzz h.fcyr" "fuzz --poison=ab h.fcyr" smoke "soak 1"; do
  case $v in fuzz*) nd='h\.fcyr' ;; smoke) nd='probe\.smcyr' ;; *) nd='^\[1/1\]' ;; esac
  # shellcheck disable=SC2086 # the verb and its operand
  ( cd "$D/ns" || exit 1; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/nshome" "$D/cli" $v >"$D/a13.out" 2>&1 ) || true
  check_unspliced_pad "axis13 $v" "$D/a13.out" "$nd" || fail=1
  if ! grep -q '^error: could not start ' "$D/a13.out"; then
    echo "FAIL axis13 $v: the program that will not start is not named on a line of its own"
    sed 's/^/    /' "$D/a13.out"; fail=1
  fi
  case $v in *poison=ab*) ;; *) continue ;; esac
  # the row, an error for each run, the verdict; nothing between them
  ab=$(sed -n '/^  h\.fcyr/,/^FAIL/p' "$D/a13.out" | sed -e 's/ *$//' -e 's|start .*/\(fuzzb*\) (|start \1 (|' | tr '\n' '|')
  if [ "$ab" != "  h.fcyr|error: could not start fuzz (error 8)|error: could not start fuzzb (error 8)|FAIL (A exit 127, B exit 127)|" ]; then
    echo "FAIL axis13 $v: the two runs are not one row, two errors and a verdict: $ab"; fail=1
  fi
done

# ── axis 14 — a compiler that will not start closes the row first (6.8.2) ──
mkdir -p "$D/nchome/bin"
for f in cycc cycc_cx; do echo 'no program' > "$D/nchome/bin/$f"; chmod +x "$D/nchome/bin/$f"; done
cp "$W/a.cyr" "$W/t.ts" "$D/ns/"
for v in "build a.cyr o" "build --target=js t.ts o.js" "build --target=cx a.cyr o.cyx" "fuzz h.fcyr" "soak 1"; do
  case $v in fuzz*) nd='h\.fcyr' ;; soak*) nd='^\[1/1\]' ;; *) nd="^\\($(printf '%s' "$VERBS" | sed 's/|/\\|/g')\\) " ;; esac
  # shellcheck disable=SC2086 # the verb and its operands
  ( cd "$D/ns" || exit 1; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/nchome" "$D/cli" $v >"$D/a14.out" 2>&1 ) || true
  check_unspliced_pad "axis14 $v" "$D/a14.out" "$nd" || fail=1
  if ! grep -q "^error: could not start $D/nchome/bin/cycc" "$D/a14.out" || ! grep -q "$nd" "$D/a14.out"; then
    echo "FAIL axis14 $v: want the header, then the compiler that will not start named on a line of its own"
    sed 's/^/    /' "$D/a14.out"; fail=1
  fi
done
if [ "$(id -u)" -ne 0 ]; then
  chmod 000 "$D/ns/tests/tcyr"
  ( cd "$D/ns" || exit 1; CYRIUS_RESOLVED=1 CYRIUS_HOME="$D/nshome" "$D/cli" soak 1 >"$D/a14.out" 2>&1 ) || true
  chmod 755 "$D/ns/tests/tcyr"
  check_unspliced_pad "axis14 soak 1 (tests/tcyr unreadable)" "$D/a14.out" '^\[1/1\]' || fail=1
else
  echo "  SKIP axis 14's unreadable directory — root reads every directory."
  GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

if [ "$fail" -ne 0 ]; then
  echo "FAIL cli_progress_line_not_spliced"
  exit 1
fi
# 6.6.11 (K1): an axis that could not run makes the gate a SKIP (77), never a PASS.
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: cli_progress_line_not_spliced — $GATE_SKIPS axis/leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS cli_progress_line_not_spliced: 7 named-failure paths (build x4, fuzz, smoke, fail-closed tmpdir), 4 about the run (fuzz, fuzz --poison=ab, smoke, soak), 6 about a compiler that will not start or tests that cannot be listed + the fuzz compiler's notes, none spliced into an open header; $pad_with_compile of $pad_total padded headers mark the line open, $tdclose of $tdexits _cbt_tmpdir exits close it; native + js + fuzz results still land ON the header line"
exit 0
