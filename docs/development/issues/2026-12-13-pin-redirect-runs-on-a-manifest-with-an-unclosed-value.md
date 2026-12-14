# `cyrius --version` (the pin redirect) on a manifest holding a never-closed value prints the error and runs with no pin, exit 0 — OPEN

**Status:** 🟡 **OPEN** — measured 2026-12-13 by the 6.7.20 w3lib lane (unit K3, recorded under its "Blocked"); unchanged
since 6.6.20. 6.7.20's agent default a17 kept today's behaviour; filed so the user can decide.
**Placement:** 6.7.21 — repair release 3 (needs the user's decision first); filed at the 6.7.20 close (the user,
2026-12-13: "file the issues") — never 7.x.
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
