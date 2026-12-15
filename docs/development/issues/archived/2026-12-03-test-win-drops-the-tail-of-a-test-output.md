# `cyrius test --win` sometimes drops the tail of a test's output, and counts the test as passed — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane suitea, wave 1; commits `a9c426283`, `d9c0ac51e`, `a9c1271d7`. The filed loss was not reproduced. That covers sharira's full `cyrius test --win` and bhava's direct `wine … > out.raw`: in 12 full runs, four runners at once, and 448 direct wine runs, every test that passed had its whole output. a14 (6.7.21's agent default, 2026-12-14) fixes the one mechanism met: a capture file in a full TMPDIR, cut by a write that `print` / `println` ignore. On a Linux or macOS host `cyrius test` now captures a test's stdout through a pipe, including `--aarch64` under qemu and `--win` under wine. The pipe is read while the test runs and drained after the reap without waiting for end of file, so a full temp no longer cuts the output: under `ulimit -f 256` a run gave 655 lines (1,310 on the Macs) of 2,001 with rc 0, and now gives 2,001 on x86_64, qemu, wine, pi, ecb and ach. A run whose output could not be captured, held or echoed whole is `FAIL: <file> (its output could not be … whole: …)`, never a pass: `> /dev/full` went from rc 0 to rc 1, and fuzz `--poison=ab` and `coverage --exec` follow the same rule. The Windows CLI keeps cmd.exe's file redirect; on cass, 2,001 lines, rc 0. `cyrius test --help` states the grading rule. The issue is only partly closed as filed. The Ask's "treat a test whose output ends without the program's own summary as unknown" holds only for a source that calls `assert_summary(` (as since 6.6.11): a program's own summary of another shape, such as sharira's `parity summary`, is still not read, and the help says so instead of carrying the interim "--win output may be cut" note. The drain after the reap does not wait for end of file, by design, since the waited process is wine itself. bhava's direct wine run lies outside the runner, and `print` / `println` still ignore a failed write. Rows: tests/gates/toolchain/test_capture_tail.sh (axes P1, P2, 1, 1b, 2 – 6, 4b), test_runner_bounded.sh axis 10, poison_ab_differential.sh axis 8, test_exit_code_contract.sh X7b. CHANGELOG [6.7.21] § Test suite phase A — POSIX stdout through a pipe, `assert_skip`, no tautological asserts, the ratchet)

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — measured on cyrius 6.7.18 (x86_64 Linux host, wine), 2026-12-03.
**Placement:** 6.7.21 — the Windows repairs (suitea lane, wave 1, unit T1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** 2026-12-03, by sharira's Rust → Cyrius port (its `scripts/gates.sh`, which compares every target's
test output with ELF's; `sharira/docs/development/port-parity.md` §12, §18, §19).
**Severity:** Medium (tooling). Nothing a test computes is wrong, but a gate that reads the output cannot tell a
passing run from one whose report was lost, so it fails at random or must retry.

## Summary

In a full `cyrius test --win` (every `tests/*.tcyr`), one test's stdout sometimes stops early, at a line boundary,
while its process exits 0. The runner then reports the file as passed (`12 passed, 0 failed`), and the output of the
files after it is complete. Which file and where it stops varies:

- sharira's `tests/parity.tcyr` (about 250 lines) stopped after its `math` module once, and after its `json` module
  in two other runs;
- its `tests/debug.tcyr` stopped once at M1a.

Since the parity corpus grew (2026-12-03), a full run lost part of one test's output in 3 of 6 runs.

## What narrows it

The same test, built for PE, never loses output outside the full run:

| How it ran | Complete runs |
|---|---|
| `cyrius test --win tests/parity.tcyr` (that file alone) | 3 of 3 |
| `wine build/par.exe > out` (the same harness, built with `cyrius build --win`, the test leaves included) | 8 of 8 |
| `cyrius test --win` (all 12 files) | 1 of 2, then 2 of 4 in the gates |

So the loss happens when the runner runs many PE tests one after another, not in wine running one program, and not in
the program: its exit status is 0 each time (the harness exits with the number of failing modules).

## Reproduction

```sh
cd sharira
for k in 1 2 3 4; do cyrius test --win > all_$k.log 2>&1; grep -c 'parity summary' all_$k.log; done
# each log should hold one `parity summary` line; some hold none, and `tests/parity.tcyr` is still counted passed
```

## Ask

Make the `--win` runner read each test's output to its end before it moves on, or wait until the wine process and
its console have gone; and treat a test whose output ends without the program's own summary as unknown rather than
passed, if the runner can see one. A note in `cyrius test --help` that `--win` output may be cut would help
meanwhile.

## What sharira does meanwhile

`scripts/gates.sh` reruns the PE step once when every test exited 0 but a log lacks its summary lines, and says so in
the gate log; a second loss fails the gate. A real failure fails both runs.

## bhava (2026-12-09)

A PE program run directly under wine lost the tail of its output too, with no `cyrius test` involved. bhava's probe
harness (bhava `scripts/probes/run.sh`, `target_run`) starts one wine per program, as
`env -i … wine ./p3_soak.exe > out.raw 2> out.err`, its stdout a file. Probe P3, the memory soak
(`scripts/probes/p3_soak.cyr`, 52 lines; cyrius 6.7.18, wine 11.23), ran in repeated batches while it was written
(bhava `docs/development/port-parity.md` §14.9, not pinned):

- three runs stopped after 36 or 37 of the 52 lines and exited 0; each was whole when run again alone;
- 52 runs in rounds 6 and 7, and the 209 runs that finished in round 8's batches, were whole.

P3 exits only from the end of its `main`, which returns 0, so each cut run reached its end, past the writes the file
lacks. P3 does not check what those writes returned. The batches ran under host load (load average 0.9 to 17.4 over
rounds 7 and 8). Whether another wine process ran at the same time was not recorded.

So the runner is not needed for the loss: wine running one program into a file lost it too, about 3 times in 264.
Where the bytes went (the program's writes, wine, or the redirect) was not measured.

bhava's stopgaps: run.sh compares every run with its expected file line for line, so a cut run fails as a mismatch;
`scripts/gates.sh` reruns `cyrius test --win` once when every test exited 0 and the log differs from ELF's, as
sharira's does.
