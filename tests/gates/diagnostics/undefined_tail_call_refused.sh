#!/bin/sh
# undefined_tail_call_refused.sh — 6.6.9 bite 2. A REACHABLE call to an undefined function is
# refused on every backend, whatever its shape, and every fork prints the same pre-pass
# "undefined function" warning for the ones DCE judges unreachable.
#
# ⛔ WHY. Three holes, each silent, each measured before 6.6.9:
#   1. aarch64 records a tail call (`return nosuchfn(x);`) as fixup type 4 — a `B rel26`
#      patched to UDF #0 when the target is undefined — and its reachable-undefined check
#      examined types 2 and 3 only. The build exited 0 with no diagnostic, and the binary died
#      SIGILL (qemu rc 132) at the first call. x86's tail calls are type 2, so x86 refused.
#   2. A reference from an UNREACHABLE fn that happened to come first in the fixup table marked
#      the fn "reported" without reporting it, so every later REACHABLE call of the same fn was
#      skipped. `fn dead() { return nope(1); }` above `main` calling `nope(2)` built rc 0 on
#      x86, aarch64 and PE — v6.3.2's refusal only held when the live call came first.
#   3. The four aarch64 / Mach-O forks never called `_warn_undefined_prepass`, so an undefined
#      call in an unreachable fn warned on x86 and was silent on aarch64 — and the reachable
#      form printed only the suffixed reachability line there (it read "(call site may be
#      unreachable)" — inverted, since it only ever fires for REACHABLE sites; 6.6.10 made it
#      "(reachable call site)").
#
# Anti-vacuous rows: the non-tail form is refused; `--allow-undef` still EMITS a binary; an
# undefined tail call inside an UNREACHABLE fn is NOT refused (it warns). A gate that refused
# everything, or nothing, fails one of them.
#
# The compilers are built FROM SOURCE (stage1 → cross forks), so reverting a fix turns this RED
# instead of being masked by a stale build/ binary. The two Mach-O forks cannot run on Linux;
# they share aarch64/fixup.cyr (arm64) and x86/fixup.cyr (x86) with forks measured here, and
# carry the prepass call checked structurally below. Real-hardware coverage is ecb/ach.
#
# The mutants (6.7.22): each of the three holes reopened alone (the aarch64 tail fixup unread, a dead reference
# marked reported, the pre-pass gone from a fork that runs here and from one that does not), --allow-undef ignored, a
# dead caller counted reachable, and cx's refusal gone.
# mutant: a64_tail_unread src/backend/aarch64/fixup.cyr _backend_ft_fn "if (ft >= 2 && ft <= 4) { return 1; }" => "if (ft == 2 || ft == 3) { return 1; }" -> "a64 tail: rc 0"
# mutant: rv64_tail_unread src/backend/riscv64/fixup.cyr _backend_ft_fn "if (ft >= 2 && ft <= 4) { return 1; }" => "if (ft == 2 || ft == 3) { return 1; }" -> "rv64 tail: refused without naming it"
# mutant: dead_marks_reported src/backend/common/runtime.cyr _dce_undef_site "if ((load8(live + (host >> 3)) & (1 << (host & 7))) == 0) { return 0; }" => "if ((load8(live + (host >> 3)) & (1 << (host & 7))) == 0) { S64(_fnt_offsets + idx * 8, 0 - 2); return 0; }" -> "x86 deadfirst: rc 0"
# mutant: a64_no_prepass src/main_aarch64.cyr - "\n_warn_undefined_prepass(S);" => "" -> "a64 deadtail: no pre-pass"
# mutant: macho_no_prepass src/main_aarch64_macho.cyr - "\n_warn_undefined_prepass(S);" => "" -> "src/main_aarch64_macho.cyr never calls"
# mutant: allow_undef_ignored src/backend/common/runtime.cyr _dce_undef_check "if (_allow_undef == 0 && n > 0) {" => "if (n > 0) {" -> "x86 --allow-undef tail: rc 1"
# mutant: dead_counts src/backend/common/runtime.cyr _dce_undef_site "if ((load8(live + (host >> 3)) & (1 << (host & 7))) == 0) { return 0; }" => "" -> "x86 deadtail: rc 1"
# mutant: cx_accepts src/main_cx.cyr - "if (cx_undef > 0) {" => "if (cx_undef < 0) {" -> "cx tail: rc 0"
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: undefined_tail_call_refused: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }; trap 'rm -rf "$T"' EXIT
CC=${CYCC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL undefined_tail_call_refused: no compiler at $CC"; exit 1; }
cd "$R" || exit 1
ROOT=$R
. "$ROOT/tests/gates/drivers.inc"
"$CC" < src/main.cyr > "$T/x86" 2>"$T/eb" || { echo "FAIL undefined_tail_call_refused: stage1 build failed"; sed -n 1,3p "$T/eb"; exit 1; }
chmod +x "$T/x86"
CC="$T/x86"   # it builds the rest
HERE=""       # every compiler that runs on this box as it is built, by its label (tests/gates/drivers.inc)
mkdir "$T/cc"
for d in $(drivers here=direct); do
  l=$(drv "$d" label)
  drv_cc "$d" "$T/cc" || { echo "FAIL undefined_tail_call_refused: $DRV_WHY"; exit 1; }
  [ "$l" = x86 ] || ln -s "$T/cc/$d" "$T/$l"
  HERE="$HERE $l"
done
fail=0
pass=0
_bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# ── structural: every fork that runs PARSE_PROG runs the pre-pass before it ───────────────
for f in src/main*.cyr; do
  if ! grep -q '^_warn_undefined_prepass(S);' "$f"; then _bad "$f never calls _warn_undefined_prepass (aarch64 is silent where x86 warns)"; continue; fi
  pp=$(grep -n '^_warn_undefined_prepass(S);' "$f" | head -1 | cut -d: -f1)
  pg=$(grep -n '^PARSE_PROG(S);\|^    PARSE_PROG(S);' "$f" | tail -1 | cut -d: -f1)
  if [ -z "$pg" ] || [ "$pp" -gt "$pg" ]; then _bad "$f: _warn_undefined_prepass is not before the top-level PARSE_PROG"; else pass=$((pass + 1)); fi
done

# ── fixtures ──────────────────────────────────────────────────────────────────────────────
# The filed repro, verbatim (docs/development/issues/repros/2026-09-22-aarch64-undefined-tail-call.cyr).
cat > "$T/tail.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 { return no_such_fn(2); }
var r = main();
sys_exit(r);
EOF
cat > "$T/nontail.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn main(): i64 { var x = no_such_fn(2); return x + 1; }
var r = main();
sys_exit(r);
EOF
# the dead reference comes FIRST in the fixup table
cat > "$T/deadfirst.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn dead(): i64 { return no_such_fn(1) + 1; }
fn main(): i64 { var x = no_such_fn(2); return x; }
var r = main();
sys_exit(r);
EOF
cat > "$T/deadtail.cyr" <<'EOF'
include "lib/syscalls.cyr"
fn dead(): i64 { return no_such_fn(1); }
fn main(): i64 { return 7; }
var r = main();
sys_exit(r);
EOF

# refuse <compiler> <fixture> <needle> — rc 1, the needle on stderr, no output
refuse() {
  rc=0; "$T/$1" < "$T/$2.cyr" > "$T/o" 2>"$T/e" || rc=$?
  # for a port whose compiler names the emitters it has not written and stops there (drv_notyet, drivers.inc): no image,
  # and no reachability pass. No backend of the tree does since 6.8.2
  if [ ! -s "$T/o" ] && drv_notyet "$1" "$T/e"; then drv_notyet_row "$1 $2"; return; fi
  if [ "$rc" -ne 1 ]; then _bad "$1 $2: rc $rc, expected 1 (a reachable undefined call must be refused)"; sed 's/^/      /' "$T/e" | grep -v '^      note\|routes n=' | head -3; return; fi
  if ! grep -q "$3" "$T/e"; then _bad "$1 $2: refused without naming it ('$3' missing)"; sed 's/^/      /' "$T/e" | head -3; return; fi
  pass=$((pass + 1))
}
for c in $HERE; do
  [ "$c" != cx ] || continue
  refuse "$c" tail      'refusing to emit binary with 1 reachable undefined function'
  refuse "$c" nontail   'refusing to emit binary with 1 reachable undefined function'
  refuse "$c" deadfirst 'refusing to emit binary with 1 reachable undefined function'
done
# cx has its own refusal wording (and no --allow-undef)
refuse cx tail      'undefined function(s) called (cx backend)'
refuse cx nontail   'undefined function(s) called (cx backend)'
refuse cx deadfirst 'undefined function(s) called (cx backend)'

# ── the pre-pass warning: the SAME unsuffixed line on every fork ──────────────────────────
# (cx has no reachability pass — it refuses every undefined call — so it is checked for the
# warning line only.)
for c in $HERE; do
  rc=0; "$T/$c" < "$T/deadtail.cyr" > "$T/o" 2>"$T/e" || rc=$?
  if [ "$c" != cx ]; then
    if [ ! -s "$T/o" ] && drv_notyet "$c" "$T/e"; then drv_notyet_row "$c deadtail: the image"   # the warning is held to
    elif [ "$rc" -ne 0 ] || [ ! -s "$T/o" ]; then _bad "$c deadtail: rc $rc — an undefined call in an UNREACHABLE fn must still build"; continue; fi
  fi
  if ! grep -qx "warning: undefined function 'no_such_fn'" "$T/e"; then _bad "$c deadtail: no pre-pass 'undefined function' warning (x86 prints it)"; continue; fi
  pass=$((pass + 1))
done

# ── --allow-undef still downgrades (the refusal is not unconditional) ──────────────────────
for c in x86 a64 rv64; do
  rc=0; "$T/$c" --allow-undef < "$T/tail.cyr" > "$T/o" 2>"$T/e" || rc=$?
  if [ "$rc" -ne 0 ] || [ ! -s "$T/o" ]; then _bad "$c --allow-undef tail: rc $rc, expected a binary"; else pass=$((pass + 1)); fi
done

# ── the old aarch64 behaviour, observed: the binary it USED to emit dies SIGILL ─────────────
# Only where qemu-aarch64 exists; the rows above are the gate, this one shows what it prevents.
if command -v qemu-aarch64 >/dev/null 2>&1; then
  # ⛔ 6.6.17: compiled from the ROOT like every row above. It used to compile inside $T, where
  # `include "lib/syscalls.cyr"` resolves through cycc's $CYRIUS_HOME / $HOME/.cyrius fallback —
  # the live store's lib, not this tree's — and failed under a store-less HOME. CHANGELOG [6.6.17]
  rc=0; ( ulimit -c 0 && "$T/a64" --allow-undef < "$T/tail.cyr" > "$T/tail_a64" 2>/dev/null && chmod +x "$T/tail_a64" && cd "$T" && sh -c 'qemu-aarch64 ./tail_a64' >/dev/null 2>&1 ) 2>/dev/null || rc=$?
  if [ "$rc" -eq 132 ] || [ "$rc" -eq 139 ]; then pass=$((pass + 1)); else _bad "aarch64 --allow-undef tail binary exited $rc under qemu, expected the UDF trap (132)"; fi
else echo "  SKIP: the trap the refusal prevents, on aarch64 (qemu-aarch64 is not installed)"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

if [ "$fail" -ne 0 ]; then echo "FAIL undefined_tail_call_refused: $fail row(s) red, $pass green"; exit 1; fi
if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: undefined_tail_call_refused — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS undefined_tail_call_refused: $pass rows — tail/non-tail/dead-first refused on$HERE, pre-pass warning on each, --allow-undef honoured$DRV_NOTYET_SAID"
exit 0
