#!/bin/sh
# agnos_written_fns.sh — 6.8.8: agnos_peer_fake_kernel.sh once more, with CYRIUS_RELEASE=1.
#
# WHY. The pass that writes whole fns again (src/common/fn_nodes.cyr) writes their system calls too. agnos reads r10 at
# every call, also at one with fewer than four arguments, where nothing sets it but the 0 that the emitter puts there;
# the reader sees no value in it, and the writer has to put the 0 back. No other target reads such a register, so no
# other test can tell: that gate asks a scripted kernel for the registers of every call. Its rows are the ones here.
#
# mutant: r10_left_as_it_was src/backend/x86/fn_write.cyr _fe_sysc "if (_TARGET_AGNOS == 1 && n < 5)" => "if (_TARGET_AGNOS == 1 && n < 1)" -> "polled with the caller's own max"
# CHANGELOG [6.8.8]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: agnos_written_fns: no root"; exit 1; }
n=0
out=$(CYRIUS_RELEASE=1 sh "$ROOT/tests/gates/platform/agnos_peer_fake_kernel.sh" 2>&1) || n=$?
echo "$out" | grep -v '^  ok' || true
rows=$(echo "$out" | grep -c '^  ok' || true)
if [ "$n" -ne 0 ] && [ "$n" -ne 77 ]; then echo "FAIL: agnos_written_fns: agnos_peer_fake_kernel.sh ends with $n when the pass writes the fns"; exit 1; fi
if [ "$rows" -lt 250 ]; then echo "FAIL: agnos_written_fns: only $rows rows ran"; exit 1; fi
[ "$n" -eq 0 ] || { echo "SKIP: agnos_written_fns: a row could not run, the other $rows are green (exit 77)"; exit 77; }
echo "PASS: agnos_written_fns: $rows rows with fns that the pass wrote"
