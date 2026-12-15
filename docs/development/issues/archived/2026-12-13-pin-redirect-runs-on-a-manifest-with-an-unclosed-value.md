# `cyrius --version` (the pin redirect) on a manifest holding a never-closed value prints the error and runs with no pin, exit 0 — RESOLVED

> ✅ **RESOLVED in v6.7.21** (lane suiteb, wave 1; commit `9f3e8872b` and the review fix `dce708279`. The filed repro, `cyrius --version` beside a `cyrius.cyml` whose `[x] k = ["a"` never closes, now prints `error: cyrius.cyml:7: [x] k opens a value that never closes (…)` once and exits 1 with no version line. It printed the line, then `cyrius 6.7.20`, rc 0. The decision is the agent default a2 (2026-12-14), the issue's first option; the user can turn it. The pin redirect refuses a manifest it can read but not parse on every verb, a bare `cyrius` included. The exception is `cyrius coverage --programs <glob>` / `--programs=<glob>` with no `--exec`, which keeps 6.7.10's user decision and runs as before. So a pin is no longer silently dropped, and no verb runs the wrapper's own toolchain with exit 0. Through 6.7.20 that happened for `--version` / `version`, `help` / `--help` / `-h`, `which`, `repl`, `clean`, `install`, `fmt`, `lint`, `vet`, `doc`, `deny` and `header` given a file, `init <name>` and the bare call. The second pass (CYRIUS_RESOLVED=1) is unchanged. Wave 2 extended the rule to cyriusly: lane tool's `45c7a088c` (a24, with `3f7d9bbcc` and `7432479ee` met beside it) makes `cyriusly use` and `cyriusly use <version>` refuse the same manifest in the CLI's words, rc 1, nothing written. Before, `use` reported the pin and `use 1.2.3` rewrote it, rc 0. Pinned by tests/gates/toolchain/manifest_unreadable_refused.sh axis P, 40 rows: P1 every verb and no verb, P2 a 9.9.9 marker pin that never runs, P3 the carve-out, P4 the second pass, P5 the inline-table, `"""` / `'''` string, quoted-key, `[[array]]` and legacy cyrius.toml shapes. The same gate's Y9 – Y18 (lane tool) and coverage_exec_cli.sh X3c pin it too. CHANGELOG [6.7.21] § Test suite phases B – C — the pin redirect refuses an unparsable manifest, surviving mutants killed, vacuous gates and the stub sweep (lane suiteb, wave 1))

**Status:** ✅ **RESOLVED in v6.7.21** (see the banner). Was: 🟡 **OPEN** — measured 2026-12-13 by the 6.7.20 w3lib lane (unit K3, recorded under its "Blocked"); unchanged
since 6.6.20. 6.7.20's agent default a17 kept today's behaviour; filed so the user can decide.
**Placement:** 6.7.21 — repair release 3 (suiteb lane, wave 1, unit B1; placed at the 6.7.21 open, 2026-12-14) — never 7.x.
**Discovered:** the 6.7.20 w3lib lane, applying a8 (an unreadable manifest is refused by name) to every manifest reader.
**Severity:** Low — the error is printed, but the verb runs unpinned and exits 0, so a script reads success.
**Needs:** the user's decision — refusing a broken manifest in the pin redirect would also refuse `cyrius coverage
--programs` in text mode, which 6.7.10's user decision keeps running on a broken manifest.
**Affects:** `cbt/` the pin redirect (the `.cyrius-toolchain` / `[package] cyrius` lookup every verb runs first) and
its manifest read; `cbt/manifest.cyr`.

## Summary

a8 (6.7.20) made every verb refuse a manifest it cannot READ. A manifest it can read but cannot PARSE — a value that
never closes — is reported by the pin redirect (`error: cyrius.cyml:N: [x] k opens a value that never closes`) and
the verb then runs with no pin at all, exiting 0. Refusing it would be the consistent rule, but it would also stop the
one verb 6.7.10's decision keeps running on a broken manifest.

## Reproduction

```sh
mkdir -p /tmp/pinred && cd /tmp/pinred
printf '[package]\nname = "p"\nversion = "0.1.0"\ncyrius = "6.7.20"\n\n[x]\nk = ["a"\n' > cyrius.cyml
cyrius --version; echo "rc=$?"
# prints: error: cyrius.cyml:7: [x] k opens a value that never closes
#         cyrius <the unpinned toolchain's version>
#         rc=0                       (want, if refused: rc 1 and no version line)
cd / && rm -rf /tmp/pinred
```

## Notes for the repair

- Options: refuse in the pin redirect for every verb but `coverage --programs` (the 6.7.10 carve-out, named); or
  refuse everywhere and revisit 6.7.10's decision; or keep it and document that a broken manifest leaves the verb
  unpinned.
- Rows: `tests/gates/toolchain/manifest_unreadable_refused.sh` (a8's gate) gains the parse-failure axis, built from the
  tree's CLI (CYRIUS_GATE_CLI).
