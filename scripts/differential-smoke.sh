#!/bin/sh
# scripts/differential-smoke.sh — check.sh rot-guard for the differential gate.
#
# Runs scripts/differential.sh on its tiny SMOKE corpus (git-extract OLD cycc +
# compile a few inputs with OLD & NEW in default + CYRIUS_DCE=1 modes + cmp +
# report). Asserts only that the HARNESS works end-to-end (exit 0), independent
# of working-tree diffs — so the otherwise manual-trigger differential gate
# cannot silently ROT the way the macOS self-host CI did (a gate that never runs
# is a placebo). The REAL logic-preserving verification is the full
#   sh scripts/differential.sh <old-ref>
# run by hand before a codegen refactor (the v6.3.2x perf arc).
# 6.7.21 (test-suite pass B): "the harness works" now includes its premise — each mode compared at
# least one PROGRAM (an input both compilers turned into a non-empty ELF). With build/cycc replaced
# by a stub that accepts all and emits nothing (scripts/stub-sweep.sh's stub A) this row PASSED.
# MUTATION (measured): stub A and stub B (refuses all) -> RED; build/cycc -> green. CHANGELOG [6.7.21]
exec sh "$(dirname "$0")/differential.sh" --smoke
