# sigil, sandhi and patra pass a whole remaining length to one read / write — over INT_MAX it fails on macOS and wraps on Windows — RESOLVED

> ✅ **RESOLVED in v6.7.20** (lane refold, wave 1; commits `52a4b1d51`, `3287cfd01`, `29ed92cd5`, `d9906424e`: the filed repro gives the decided result and its regression rows pin it. CHANGELOG [6.7.20] § The folded stdlibs refolded)

**Status:** ✅ **RESOLVED in v6.7.20** (see the banner). Was: 🟡 **OPEN** — met by the 6.7.19 iotls lane (unit L3), 2026-12-11, while fixing the same shape in cyrius's
own lib/ (issues/archived/2026-11-05-tula-io-loops-one-request-over-int-max-fails-on-macos.md). Present at the folds'
6.7.19 tags (sigil 3.14.5, sandhi 1.14.8, patra 1.17.1).
**Placement:** 6.7.20 — repair release 2 (refold lane, wave 1, unit F1; placed at the 6.7.20 open, 2026-12-12) — never 7.x.
**Discovered:** 2026-12-11, by the 6.7.19 iotls lane (its handoff's "Notes for integration").
**Severity:** Low. Only a single request over 2^31 − 1 bytes meets it: macOS refuses a read / write count over INT_MAX
(`EINVAL`), and Windows' `ReadFile` / `WriteFile` take a 32-bit count, so a 2^32 bound wraps to 0. A loop that
hands the whole remaining length to one call then reads or writes nothing.

## The sites (vendored line numbers at 6.7.19)

- sigil: `agnosys_run_capture_timeout` (lib/sigil.cyr:738), `agnosys_read_fd_to_str` (:1154), `agnosys_write_all`
  (:1182), `_rj_read_file` (:37413).
- sandhi: `_sandhi_dl_fd_sink` (lib/sandhi.cyr:16759) — a download sink: a body over INT_MAX on macOS.
- patra: `jsonl_read` (lib/patra.cyr:6826).

## Fix

Each asks the kernel for at most 1 GiB per call and loops, as cyrius's lib/io.cyr does since 6.7.19
(`_io_rw_chunk`), at the fold's source; then a patch release of each fold and a byte-identical re-vendor.

## Acceptance

A row per fold (its own tests) driving each site with a request bound over 2^32 on a sparse file or a pipe, green on
macOS (ecb / ach) and Windows (cass), as tests/tcyr/crossos/io_rw_over_int_max.tcyr does for lib/io.cyr.
