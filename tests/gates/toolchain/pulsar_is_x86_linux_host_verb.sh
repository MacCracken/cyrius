#!/bin/sh
# pulsar_is_x86_linux_host_verb.sh — v6.6.6 (bite 24c).
#
# `cyrius pulsar` SAYS it is an x86-64-Linux-host verb, before it does anything, and still
# runs on an x86-64 Linux host.
#
# ⛔ WHAT IT DID BEFORE. `cmd_pulsar` is an orchestrator for one host and nothing said so:
# it rebuilds the TRACKED x86-64 Linux `build/cycc` from `src/main.cyr`, then builds the
# aarch64 cross compilers *with that binary* (x86-hosted by construction), then the tools,
# then runs `scripts/install.sh --refresh-only`. Both literals are right FOR THAT HOST —
# which is why they stay — but off it the first `_pulsar_raw_compile` execs an x86-64 Linux
# ELF that cannot run, the child exits 127, and the verb prints `error: cycc compile
# failed`: a message about the COMPILER for a problem that is about the VERB. A user on
# ecb or pi reads that as a broken toolchain and goes looking in the wrong place.
#
# ⭐ AXIS 4 TIES THE REFUSAL TO THE RECIPE IT IS ABOUT. "pulsar is x86-64-Linux-only" is a
# claim about what `cmd_pulsar` actually compiles, not about cbt in general, so the recipe
# is re-derived every run: if pulsar ever becomes per-target (asking `_self_host_src()` for
# its own stages), this turns RED rather than leaving a now-wrong refusal in place — the
# same reason `emit_js_per_host_fork.sh` re-derives the include graph.
#
# ⭐ AXIS 3's POSITIVE CONTROL IS LOAD-BEARING: refusing everywhere satisfies axes 1, 2 and
# 4 and would break the only host that can run the verb at all.
#
# ⭐ AXIS 2 ALSO CHECKS THE PROGRESS LINE IS NOT PRINTED. The check is the first statement
# of `cmd_pulsar` deliberately — `_status("pulsar: rebuilding from source...")` used to be
# first, and a refusal after it reads as a rebuild that then failed (bite 24d's defect,
# pinned here at the site that would otherwise reintroduce it).
#
# MUTATION LEDGER (measured; each mutant a `git archive HEAD` copy with one file overlaid,
# the aarch64 cross compiler and BOTH CLIs rebuilt from it, gate re-run against it)
#   M1. the host check deleted (the HEAD shape)
#       -> RED: axis 1, axis 2 (the aarch64 CLI prints `pulsar: rebuilding from source...`
#          and then `error: cycc compile failed`)
#   M2. the check moved BELOW the `_status(...)` progress line
#       -> RED: axis 1 (order) and axis 2 (the progress line is printed first)
#   M3. `_pulsar_host_is_x86_linux()` returns 0 unconditionally
#       -> RED: axis 3, the positive control, ALONE
#   M4. `_pulsar_host_is_x86_linux()` grows its own `#ifdef` ladder instead of asking
#       `_self_host_src()`  -> RED: axis 1 (the duplicate-mapping check)
#   Real tree -> GREEN.
#
# ⚠ qemu-aarch64 is an EMULATOR, not hardware. The REAL-HARDWARE pass was run by hand on
# pi (aarch64, Linux 6.8.0-1064-raspi), with the tracked aarch64-native cycc placed as
# build/cycc so the verb could get as far as possible. Pre-fix:
#   pulsar: rebuilding from source...
#     cycc...
#   error: cycc stage-2 compile failed            (exit 1)
# Fixed: the named refusal, no progress line (exit 1). In a REAL ARM checkout build/cycc
# is the tracked x86-64 ELF, so the pre-fix message is `cycc compile failed` from stage 1
# instead — same shape, one stage earlier. See CHANGELOG [6.6.6].
# Re-run by programs/dev/mutate.cyr (6.7.22): M1, the host check never refuses; M3, it refuses everywhere.
# mutant: any_host cbt/pulsar.cyr cmd_pulsar "if (_pulsar_host_is_x86_linux() == 0) {" => "if (_pulsar_host_is_x86_linux() == 9) {" -> "axis2: the failure does not say pulsar is an x86-64 Linux-host verb"
# mutant: no_host cbt/pulsar.cyr _pulsar_host_is_x86_linux "== 1) { return 1; }" => "== 1) { return 0; }" -> "axis3 (positive control): the x86-64 Linux CLI refused its own verb"
# 6.8.2: the riscv64 CLI is axis 2's second host; it started the rebuild, `_self_host_src()` answering src/main.cyr there.
# mutant: rv_takes_x86 cbt/build.cyr _self_host_src "return \"src/main_riscv64.cyr\";" => "return \"src/main.cyr\";" -> "axis2: the refusal does not NAME the fork this host's compiler is built from (riscv64"
# 6.8.4: THE COMMAND THE REFUSAL NAMES WORKS. It was `cat <source> | ./build/cycc > cycc.new`, and build/cycc is the program
# that does not start there. Axis 5: in a home with a space in its path the refusal prints one command line, it names the
# installed compiler and no ./build/cycc, and a shell that is given the line writes what the installed compiler writes for
# that source. With no compiler installed it says to install one. `cyrius self` and `cyrius soak` in a checkout take the
# tracked build/cycc too: they said "could not start ./build/cycc (error 8)", soak once an iteration. They name it once,
# with the same command. The x86-64 Linux CLI starts it, as before, and so does another host's CLI once build/cycc is its own.
# `cyrius build` there says it too, under "could not start": the build/cycc of that row has the ELF header of an x86_64
# program and nothing behind it, for under qemu-user a whole one is started by the x86_64 host.
# mutant: build_unhinted cbt/build.cyr _exec_say "    if (_cc_is_foreign(_exec_path) == 1) { _own_cc_hint(); }\n" => "" -> "axis5: riscv64 build"
# mutant: names_build_cc cbt/pulsar.cyr _own_cc_command "    var cc = make_path(_home, \"bin/cycc\");" => "    var cc = \"./build/cycc\";" -> "axis5: aarch64 pulsar"
# mutant: unquoted_home cbt/pulsar.cyr _own_cc_command "    _ew(\"    \\\"\");\n    _ew(cc);\n    _ew(\"\\\" < \");" => "    _ew(\"    \");\n    _ew(cc);\n    _ew(\" < \");" -> "axis5: aarch64 pulsar"
# mutant: none_there_unsaid cbt/pulsar.cyr _own_cc_command "if (file_exists(cc) == 0) {" => "if (file_exists(cc) == 9) {" -> "axis5: riscv64 pulsar, nothing installed"
# mutant: self_starts_it cbt/commands/self.cyr cmd_self "    if (_self_cc_refused(\"self-host\", _cc) == 1) { return 1; }\n" => "" -> "axis5: riscv64 self"
# mutant: soak_starts_it cbt/commands/soak_smoke.cyr cmd_soak "    if (_self_cc_refused(\"soak\", soak_cc) == 1) { _skip_deps = saved_skip_deps; return 1; }\n" => "" -> "axis5: riscv64 soak"
# mutant: x86_refused_too cbt/pulsar.cyr _cc_is_foreign " || _pulsar_host_is_x86_linux() == 1" => "" -> "axis5 (positive control): the x86-64 Linux CLI"
# mutant: own_cc_refused cbt/pulsar.cyr _cc_is_foreign " || load16(&h + 18) != 62" => "" -> "axis5 (positive control): riscv64 self"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pulsar_is_x86_linux_host_verb: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL pulsar_is_x86_linux_host_verb: no compiler at $CC"; exit 1; }
P=cbt/pulsar.cyr
[ -f "$P" ] || { echo "FAIL pulsar_is_x86_linux_host_verb: missing $P"; exit 1; }
fail=0

# ── axis 1 — the check is FIRST, and derives from the one mapping ────────────────────
body=$(awk '/^fn cmd_pulsar\(\): i64 \{/{on=1} on{print} on && /^\}/{exit}' "$P" || true)
if [ -z "$body" ]; then
  echo "FAIL axis1: could not extract cmd_pulsar from $P"
  echo "FAIL pulsar_is_x86_linux_host_verb"; exit 1
fi
gl=$(printf '%s\n' "$body" | grep -n '_pulsar_host_is_x86_linux()' | head -1 | cut -d: -f1 || true)
sl=$(printf '%s\n' "$body" | grep -n '_status(' | head -1 | cut -d: -f1 || true)
cl=$(printf '%s\n' "$body" | grep -n '_pulsar_raw_compile(' | head -1 | cut -d: -f1 || true)
if [ -z "${gl:-}" ]; then
  echo "FAIL axis1: cmd_pulsar does not ask _pulsar_host_is_x86_linux() — it will exec an"
  echo "            x86-64 Linux ELF on any host and report 'cycc compile failed'"
  fail=1
else
  if [ -n "${sl:-}" ] && [ "$gl" -ge "$sl" ]; then
    echo "FAIL axis1: the host check is at line $gl of cmd_pulsar, AFTER the _status()"
    echo "            progress line at $sl — the refusal then reads as a rebuild that failed"
    fail=1
  fi
  if [ -n "${cl:-}" ] && [ "$gl" -ge "$cl" ]; then
    echo "FAIL axis1: the host check is at line $gl, AFTER the first _pulsar_raw_compile at $cl"
    fail=1
  fi
fi
pred=$(awk '/^fn _pulsar_host_is_x86_linux\(\): i64 \{/,/^\}/' "$P" || true)
if [ -z "$pred" ]; then
  echo "FAIL axis1: _pulsar_host_is_x86_linux is missing from $P"
  fail=1
else
  printf '%s\n' "$pred" | grep -q '_self_host_src()' || {
    echo "FAIL axis1: _pulsar_host_is_x86_linux does not derive from _self_host_src() — a"
    echo "            second copy of the per-target mapping is how bite 23a's defect returns"
    fail=1
  }
  if printf '%s\n' "$pred" | grep -q '#ifdef'; then
    echo "FAIL axis1: _pulsar_host_is_x86_linux has grown its own #ifdef target ladder"
    fail=1
  fi
fi

# ── axis 4 — the RECIPE the refusal is about is still the x86-64 Linux one ────────────
printf '%s\n' "$body" | grep -q '_pulsar_raw_compile("build/cycc", "src/main.cyr"' || {
  echo "FAIL axis4: cmd_pulsar no longer builds src/main.cyr with build/cycc. The refusal"
  echo "            claims pulsar is x86-64-Linux-only BECAUSE of that recipe; if the verb"
  echo "            became per-target the refusal is now wrong, not merely stale."
  fail=1
}
nstage=$(printf '%s\n' "$body" | grep -c '_pulsar_raw_compile(' || true)
if [ "${nstage:-0}" -lt 3 ]; then
  echo "FAIL axis4: found only ${nstage:-0} _pulsar_raw_compile stages (want >= 3) — extraction is vacuous"
  fail=1
fi

# ── build the CLIs ───────────────────────────────────────────────────────────────────
cat cbt/cyrius.cyr | "$CC" > "$D/cli_x86" 2>"$D/cli_x86.err" || true
if [ ! -s "$D/cli_x86" ]; then
  echo "FAIL: could not build the x86-64 Linux CLI"; sed 's/^/    /' "$D/cli_x86.err"
  echo "FAIL pulsar_is_x86_linux_host_verb"; exit 1
fi
chmod +x "$D/cli_x86"
# <arch>:<the fork that writes for it from x86_64>:<the fork its host runs>
EMU=""
# driver-names: the forks of the two other Linux hosts, not every driver
for h in aarch64:main_aarch64.cyr:main_aarch64_native.cyr riscv64:main_riscv64.cyr:main_riscv64.cyr; do
  a=${h%%:*}; x=${h#*:}; x=${x%%:*}
  if ! command -v "qemu-$a" >/dev/null 2>&1; then
    echo "  SKIP axis 2, $a — qemu-$a not installed. (install qemu-user; axis 2 is what"
    GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
    echo "       proves the refusal actually fires rather than merely being written down)"
    continue
  fi
  cat "src/$x" | "$CC" > "$D/cc_$a" 2>"$D/cc_$a.err"
  if [ ! -s "$D/cc_$a" ]; then
    echo "FAIL: could not build the $a-emitting cross compiler"; sed 's/^/    /' "$D/cc_$a.err"; fail=1; continue
  fi
  chmod +x "$D/cc_$a"
  cat cbt/cyrius.cyr | "$D/cc_$a" > "$D/cli_$a" 2>"$D/cli_$a.err" || true
  if [ -s "$D/cli_$a" ]; then chmod +x "$D/cli_$a"; EMU="$EMU $h"
  else echo "FAIL: could not build the $a CLI"; sed 's/^/    /' "$D/cli_$a.err"; fail=1; fi
done

# A throwaway workspace: pulsar must not be pointed at the real checkout, and a fake one
# is enough — the decision under test happens before anything is compiled.
W="$D/w"; mkdir -p "$W/src" "$W/build"
cp "$CC" "$W/build/cycc"
printf 'fn main(): i64 { return 0; }\n' > "$W/src/main.cyr"
printf 'fn main(): i64 { return 0; }\n' > "$W/src/main_aarch64_native.cyr"
: > "$W/src/main_cx.cyr"   # a compiler's tree (`_is_compiler_tree`, 6.8.8)
printf 'fn main(): i64 { return 0; }\n' > "$W/src/main_riscv64.cyr"
echo "0.0.0-probe" > "$W/VERSION"

# ── axis 2 — every other Linux host's CLI refuses BY NAME, before printing any progress ──
EMUS=""
for h in $EMU; do
  a=${h%%:*}; n=${h##*:}; o="$D/a2_$a.out"
  EMUS="$EMUS $a"
  rc=0
  ( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "qemu-$a" "$D/cli_$a" pulsar >"$o" 2>&1 ) || rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "FAIL axis2: the $a CLI exited 0 for a verb it cannot run"
    sed 's/^/    /' "$o"; fail=1
  fi
  grep -q 'x86-64 Linux-host verb' "$o" || {
    echo "FAIL axis2: the failure does not say pulsar is an x86-64 Linux-host verb ($a)"
    sed 's/^/    /' "$o"; fail=1; }
  grep -q "src/$n" "$o" || {
    echo "FAIL axis2: the refusal does not NAME the fork this host's compiler is built from ($a: src/$n)"
    sed 's/^/    /' "$o"; fail=1; }
  if grep -q 'rebuilding from source' "$o"; then
    echo "FAIL axis2: the progress line was printed before the refusal ($a) — it reads as a"
    echo "            rebuild that then failed, not as a verb that does not apply here"
    sed 's/^/    /' "$o"; fail=1
  fi
  if grep -q 'cycc compile failed' "$o"; then
    echo "FAIL axis2: still reports 'cycc compile failed' ($a) — a message about the compiler"
    echo "            for a problem that is about the verb"
    sed 's/^/    /' "$o"; fail=1
  fi
done

# ── axis 3 — POSITIVE CONTROL: the x86-64 Linux CLI gets PAST the check ──────────────
# It is not expected to finish (the workspace is a stub), only to be allowed to start.
( cd "$W" || exit 1; ulimit -c 0; CYRIUS_RESOLVED=1 "$D/cli_x86" pulsar >"$D/a3.out" 2>&1 ) || true
if grep -q 'x86-64 Linux-host verb' "$D/a3.out"; then
  echo "FAIL axis3 (positive control): the x86-64 Linux CLI refused its own verb"
  sed 's/^/    /' "$D/a3.out"; fail=1
fi
grep -q 'rebuilding from source' "$D/a3.out" || {
  echo "FAIL axis3 (positive control): the x86-64 Linux CLI never started the rebuild"
  sed 's/^/    /' "$D/a3.out"; fail=1; }

# ── axis 5 — the command it names works, and `self` / `soak` name it too ─────────────
printf '[package]\nname = "cyrius"\nversion = "0.0.0"\n' > "$W/cyrius.cyml"
H="$D/a home"; mkdir -p "$H/.cyrius/bin" "$D/none"
# hint <arch> <verb> <the error line> <home>: the CLI of <arch> in the checkout; its output in $D/a5
hint() {
  a=$1; v=$2; h=$4; rc=0
  ( cd "$W" || exit 1; ulimit -c 0; env -i PATH=/usr/bin:/bin HOME="$h" TMPDIR="$D" CYRIUS_RESOLVED=1 "qemu-$a" "$D/cli_$a" $v > "$D/a5" 2>&1 ) || rc=$?
  cmds=$(grep -c ' > cycc\.new$' "$D/a5" || true); line=$(grep ' > cycc\.new$' "$D/a5" | sed 's/^ *//' || true)
  [ "$rc" = 1 ] && [ "$cmds" = 1 ] && [ "$(grep -cxF "$3" "$D/a5" || true)" = 1 ] && ! printf '%s\n' "$line" | grep -q 'build/cycc'
}
X86CC="./build/cycc is an x86_64 Linux program, not this machine's compiler"
for h in $EMU; do
  a=${h%%:*}; n=${h##*:}
  cp "$D/cc_$a" "$H/.cyrius/bin/cycc"; "$D/cc_$a" < "$W/src/$n" > "$D/want" 2>/dev/null
  for v in pulsar self "soak 3"; do
    case $v in
      pulsar) e="error: pulsar is an x86-64 Linux-host verb and this is not an x86-64 Linux host" ;;
      self) e="error: self-host: $X86CC" ;;
      *) e="error: soak: $X86CC" ;;
    esac
    rm -f "$W/cycc.new"
    if hint "$a" "$v" "$e" "$H" && ( cd "$W" && env -i PATH=/usr/bin:/bin sh -c "$line" ) 2>/dev/null && [ -s "$D/want" ] && cmp -s "$W/cycc.new" "$D/want" \
       && ! grep -q 'could not start\|no compiler is installed' "$D/a5"; then
      echo "  ok axis5: $a $v: the command it names writes this host's compiler"
    else
      echo "FAIL axis5: $a $v: rc $rc, $cmds command line(s) [$line], $([ -s "$W/cycc.new" ] && echo "other bytes" || echo "nothing") written"
      sed 's/^/    /' "$D/a5" | head -12; fail=1
    fi
    rm -f "$W/cycc.new"
  done
  if hint "$a" pulsar "error: pulsar is an x86-64 Linux-host verb and this is not an x86-64 Linux host" "$D/none" \
     && grep -qxF '  no compiler is installed there yet: install a release first' "$D/a5"; then echo "  ok axis5: $a pulsar, nothing installed: it says so"
  else echo "FAIL axis5: $a pulsar, nothing installed: $(tail -1 "$D/a5")"; fail=1; fi
  mv "$W/build/cycc" "$D/x86cc"; head -c 64 "$D/x86cc" > "$W/build/cycc"; chmod +x "$W/build/cycc"
  if hint "$a" "build src/main.cyr out" "error: could not start ./build/cycc (error 8)" "$H" && [ "$line" = "\"$H/.cyrius/bin/cycc\" < src/$n > cycc.new" ]; then
    echo "  ok axis5: $a build: it could not start build/cycc, and names the command"
  else echo "FAIL axis5: $a build: rc $rc, $cmds command line(s) [$line]"; sed 's/^/    /' "$D/a5" | head -6; fail=1; fi
  mv -f "$D/x86cc" "$W/build/cycc"
  # its own compiler as build/cycc: self starts it (here a program for that host, which writes nothing)
  mv "$W/build/cycc" "$D/x86cc"; cp "$D/want" "$W/build/cycc"; chmod +x "$W/build/cycc"
  hint "$a" self none "$H" || true
  if grep -q "is an x86_64 Linux program" "$D/a5" || ! grep -q "self-host step 1 (./build/cycc" "$D/a5"; then
    echo "FAIL axis5 (positive control): $a self does not start a build/cycc that is its own: $(tail -1 "$D/a5")"; fail=1
  fi
  mv -f "$D/x86cc" "$W/build/cycc"
done
( cd "$W" || exit 1; env -i PATH=/usr/bin:/bin HOME="$H" TMPDIR="$D" CYRIUS_RESOLVED=1 "$D/cli_x86" self > "$D/a5" 2>&1 ) || true
if grep -q "is an x86_64 Linux program" "$D/a5" || ! grep -q "cycc==cycc\|cycc!=cycc\|self-host step" "$D/a5"; then
  echo "FAIL axis5 (positive control): the x86-64 Linux CLI refuses the build/cycc it can start: $(tail -1 "$D/a5")"; fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "FAIL pulsar_is_x86_linux_host_verb"
  exit 1
fi
# 6.6.11 (K1): an axis that could not run makes the gate a SKIP (77), never a PASS.
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: pulsar_is_x86_linux_host_verb — $GATE_SKIPS axis/leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS pulsar_is_x86_linux_host_verb: check is first and derives from _self_host_src(); $nstage x86 build stages; the $(echo $EMUS | sed 's/ / and /g') CLIs refuse by name with no progress line, and the command they name works; x86-64 Linux CLI still starts (qemu, not hardware)"
exit 0
